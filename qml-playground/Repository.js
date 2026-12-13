// Git plumbing. Every invocation uses the backend's isolated Process runner.

function slot(key) {
  const match = /^([0-9a-f]{6}):([A-Za-z0-9_-]+)$/.exec(key);
  return match ? match[2] + "-" + match[1] : "";
}

function nul(text) {
  return text.split("\0").filter(Boolean);
}

function serial(values, action) {
  return values.reduce((pending, value) => pending.then(() => action(value)), Promise.resolve());
}

function conflictStages(index, rel) {
  const stages = {base: null, mine: null, incoming: null};
  const names = ["base", "mine", "incoming"];
  for (const entry of nul(index)) {
    const tab = entry.indexOf("\t");
    if (tab < 0 || entry.slice(tab + 1) !== rel)
      continue;
    const [mode, blob, stage] = entry.slice(0, tab).split(" ");
    if (/^[123]$/.test(stage))
      stages[names[Number(stage) - 1]] = {mode, blob};
  }
  return stages.mine || stages.incoming ? stages : null;
}

function matchingResolution(stages, saved) {
  if (!stages)
    return false;
  return ["base", "mine", "incoming"].every(side => stages[side]?.blob === saved[side]?.blob
    && stages[side]?.mode === saved[side]?.mode);
}

function rememberResolution(receipt, rel, content, stages) {
  const resolutions = receipt.resolutions.filter(entry => entry.rel !== rel);
  resolutions.push({rel, content, stages});
  return Object.assign({}, receipt, {resolutions});
}

function conflictRecovery(receipt, mergeHead, included) {
  if (!receipt)
    return mergeHead ? "active" : "none";
  if (mergeHead && mergeHead !== receipt.incomingTip)
    return "mismatch";
  if (!mergeHead && included)
    return "finished";
  return mergeHead && !receipt.waiting ? "active" : "waiting";
}

function encodeConflictLines(contents) {
  const lines = [];
  const ids = new Map();
  const inputs = contents.map(content => (content.match(/[^\n]*\n|[^\n]+$/g) || []).map(line => {
    if (!ids.has(line)) {
      ids.set(line, lines.length);
      lines.push(line);
    }
    return ids.get(line) + "\n";
  }).join(""));
  return {lines, inputs};
}

function decodeConflictParts(output, lines, status) {
  const markers = ["<<<<<<< mine", "||||||| base", "=======", ">>>>>>> incoming"];
  const fields = ["text", "mine", "base", "incoming"];
  let field = 0;
  let conflicts = 0;
  let part = {text: ""};
  const parts = [];
  const tokens = output.split("\n");
  if (tokens.pop() !== "")
    throw new Error("Invalid conflict output");
  for (const token of tokens) {
    if (token === markers[field]) {
      if (field === 0) {
        if (part.text)
          parts.push(part);
        part = {mine: "", base: "", incoming: ""};
      } else if (field === 3) {
        parts.push(part);
        ++conflicts;
        part = {text: ""};
      }
      field = (field + 1) % fields.length;
    } else {
      if (!/^(0|[1-9][0-9]*)$/.test(token) || Number(token) >= lines.length)
        throw new Error("Invalid conflict output");
      part[fields[field]] += lines[Number(token)];
    }
  }
  if (field !== 0 || Math.min(conflicts, 127) !== status)
    throw new Error("Invalid conflict output");
  if (part.text)
    parts.push(part);
  return parts;
}

function treeEntries(text) {
  const entries = new Map();
  for (const row of nul(text)) {
    const tab = row.indexOf("\t");
    entries.set(row.slice(tab + 1), row.slice(0, tab));
  }
  return entries;
}

function draftPathUnchanged(before, after, rel) {
  return before.get(rel) === after.get(rel) && draftPathWritable(after, rel);
}

function draftPathWritable(entries, rel) {
  const leaf = entries.get(rel);
  if (leaf && !/^100(?:644|755) blob /.test(leaf))
    return false;
  for (let end = rel.indexOf("/"); end !== -1; end = rel.indexOf("/", end + 1)) {
    const entry = entries.get(rel.slice(0, end));
    if (entry && !entry.startsWith("040000 tree "))
      return false;
  }
  return true;
}

function draftOverlaps(before, after, changes) {
  return Object.keys(changes).filter(rel => !draftPathUnchanged(before, after, rel));
}

function rebasedDraft(draft, base, changes) {
  return Object.keys(changes).length ? {id: draft.id, generation: draft.generation + 1, base, changes} : null;
}

function sameDraftGeneration(left, right) {
  return left.id === right.id && left.generation === right.generation && left.base === right.base;
}

function sameDraftTarget(left, right) {
  return left.selected === right.selected && left.directory === right.directory && left.head === right.head
    && left.base === right.base && left.receipt.tip === right.receipt.tip
    && left.receipt.version === right.receipt.version && left.receipt.activationId === right.receipt.activationId;
}

function validDraftPath(rel) {
  return typeof rel === "string" && !rel.includes("\0") &&
    rel.split("/").every(part => part && ![".", "..", ".git"].includes(part.toLowerCase()));
}

function isDraftResolution(choice) {
  return choice === null || typeof choice === "string" || choice?.takeIncoming === true;
}

function draftBlobText(content, supported, allowUnsupported) {
  if (supported)
    return content;
  if (!allowUnsupported)
    throw new Error("Unsupported draft text");
  // Undefined is an undisplayable side; null means absent.
  return undefined;
}

function draftChoiceMatchesIncoming(choice, comparison, rel, hashText) {
  if (choice?.takeIncoming === true)
    return Promise.resolve(true);
  if (!draftPathWritable(comparison.after, rel))
    return Promise.resolve(false);
  const entry = comparison.after.get(rel);
  if (!entry || choice === null)
    return Promise.resolve(!entry && choice === null);
  return hashText(choice).then(hash => hash === entry.split(" ")[2]);
}

function open(run, fs, data) {
  const repository = data + "/repo.git";
  const options = ["-c", "user.name=QML Playground", "-c", "user.email=playground@localhost",
    "-c", "user.useConfigOnly=true", "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgsign=false",
    "-c", "tag.gpgSign=false", "-c", "core.attributesFile=/dev/null", "-c", "core.autocrlf=false",
    "-c", "maintenance.auto=false", "-c", "gc.auto=0"];
  const gitIn = (dir, args, cwd, env, allow, input) => run(["git"].concat(options,
    cwd ? ["-C", cwd] : ["--git-dir=" + dir], args), env, input, allow);
  const git = (args, cwd, env, allow, input) => gitIn(repository, args, cwd, env, allow, input);
  const text = promise => promise.then(result => result.text.trim());
  const initBare = (dir, branch) => run(["git"].concat(options,
    ["init", "--quiet", "--bare", "--initial-branch=" + branch, "--template=", dir]));
  const init = () => initBare(repository, "unused");
  const removeWorktree = dir => git(["worktree", "remove", "--force", dir]);

  function sweepStagedRoots() {
    return git(["worktree", "list", "--porcelain", "-z"])
      .then(result => fs(["sweep-staged-roots", data], JSON.stringify(result.text)))
      .then(result => {
        let [removed, worktrees] = JSON.parse(result.text);
        return serial(worktrees, path => removeWorktree(path).then(() => { ++removed; }, error => {
          console.warn("QML Playground startup sweep: " + path + ": " + error.message);
        })).then(() => {
          console.info("QML Playground startup sweep: removed " + removed + " staged roots");
          return removed;
        });
      });
  }

  function commitTree(invoke, tree, parent, message) {
    return text(invoke(["commit-tree", tree].concat(parent ? ["-p", parent] : [], ["-m", message])));
  }

  function restoreSubject(hash) {
    return "Restore " + hash.slice(0, 12);
  }

  function captureReceipt(tip, body) {
    const match = /^Playground-Capture: (\d+\.\d+\.\d+) (\d+)$/.exec(body.trim());
    const activationId = match ? Number(match[2]) : NaN;
    return Number.isSafeInteger(activationId) ? {tip, version: match[1], activationId} : null;
  }

  function versions(work, contains, namesPath, shipped, firstFileVersion = false) {
    const versionNames = () => fs(["read-sidecar", namesPath]).then(result => JSON.parse(result.text) ?? {});

    function setVersionName(hash, label) {
      if (!/^[0-9a-f]{40}$/.test(hash))
        throw new Error("Expected a full version ID");
      return contains(hash).then(reachable => {
        if (!reachable)
          throw new Error("Version does not belong to this " + (firstFileVersion ? "file" : "plugin"));
        return versionNames();
      }).then(names => {
        if (label)
          names[hash] = label;
        else
          delete names[hash];
        return fs(["write-sidecar", namesPath], JSON.stringify(names));
      });
    }

    function history() {
      return Promise.all([shipped(), versionNames(),
        work(["log", "--topo-order", "-z", "--format=%H%x00%h%x00%aI%x00%s%x00%P%x00%b", "HEAD"])
      ]).then(([tags, names, log]) => {
        const fields = log.text.split("\0");
        const rows = [];
        const byHash = new Map();
        for (let i = 0; i + 5 < fields.length; i += 6) {
          const [commit, short, date, subject, parentList, body] = fields.slice(i, i + 6);
          const upstream = tags.filter(pair => pair[0] === commit).map(pair => pair[1]);
          const captured = captureReceipt(commit, body);
          const parents = parentList ? parentList.split(" ") : [];
          const restored = /^Restore ([0-9a-f]{12}|[0-9a-f]{40})$/.exec(subject);
          const original = captured || upstream.length || (firstFileVersion && !parents.length);
          const outside = firstFileVersion && subject === "Changed outside the Playground";
          const kind = original ? "original" : parents.length > 1 ? "merge" : restored ? "restore" : outside ? "outside" : "edit";
          const row = {commit, short, date, subject, upstream, kind, name: typeof names[commit] === "string" ? names[commit] : "",
            version: captured?.version || upstream[0] || "", incoming: kind === "merge" ? parents[1] : "",
            restored: restored?.[1] || ""};
          rows.push(row);
          byHash.set(commit, row);
        }
        for (const row of rows) {
          if (row.kind === "merge")
            row.version = byHash.get(row.incoming)?.version || "";
        }
        return rows;
      });
    }

    return {history, setVersionName};
  }

  function forFile(key) {
    if (!/^file:[0-9a-f]{32}$/.test(key))
      throw new Error("Expected a file slot");
    const folder = data + "/files/" + key;
    const directory = folder + "/history";
    const branch = "refs/heads/versions";
    const work = (args, allow, input) => gitIn(directory, args, null, null, allow, input);
    const head = () => text(work(["rev-parse", "--verify", "--quiet", "HEAD"], [1, 128]));
    const contains = hash => work(["merge-base", "--is-ancestor", hash, "HEAD"], [1])
      .then(result => !result.code);
    const {history, setVersionName} = versions(work, contains, directory + "/names.json", () => [], true);

    function fileTree(content) {
      return text(work(["hash-object", "-w", "--stdin"], null, content)).then(blob =>
        text(work(["mktree"], null, "100644 blob " + blob + "\tsource.qml\n")));
    }

    function accept({parent, hash}) {
      return head().then(current => current === hash ? hash
        : work(["update-ref", branch, hash, parent || ""]).then(() => hash));
    }

    function prepare(tree, parent, subject) {
      return commitTree(work, tree, parent, subject).then(hash => ({parent, hash, subject}));
    }

    function blob(hash) {
      if (!/^[0-9a-f]{40}$/.test(hash))
        throw new Error("Expected a full file version ID");
      return work(["cat-file", "blob", hash + ":source.qml"]).then(result => result.text);
    }

    function snapshot() {
      return head().then(hash => hash ? blob(hash).then(content => ({hash, content})) : null);
    }

    function create(read) {
      return head().then(parent => parent || Promise.resolve().then(read).then(content =>
        fs(["mkdir", folder]).then(() => initBare(directory, "versions"))
          .then(() => fileTree(content)).then(tree => prepare(tree, "", "As you opened it")).then(accept)));
    }

    function prepareSave(content, outside = false) {
      return head().then(parent => fileTree(content).then(tree =>
        prepare(tree, parent, outside ? "Changed outside the Playground" : "Apply Playground changes")));
    }

    function prepareRevert(hash) {
      return contains(hash).then(reachable => {
        if (!reachable)
          throw new Error("Version does not belong to this file");
        return Promise.all([head(), text(work(["rev-parse", hash + "^{tree}"]))]).then(([parent, tree]) =>
          prepare(tree, parent, restoreSubject(hash)));
      });
    }

    function forget() {
      return fs(["forget-file-versions", folder]);
    }

    return {head, blob, snapshot, create, prepareSave, prepareRevert, accept, history, setVersionName, forget};
  }

  function mergeText(contents) {
    const {lines, inputs} = encodeConflictLines(contents);
    const names = ["mine", "base", "incoming"];
    const payload = {};
    names.forEach((name, i) => { payload[name] = inputs[i]; });
    const conflicts = Array.from({length: 127}, (_, i) => i + 1);
    return fs(["stage", data]).then(result => {
      const dir = result.text.replace(/\n$/, "");
      const paths = names.map(name => dir + "/" + name);
      const cleanup = () => serial(paths, path => fs(["unlink", path])).then(() => fs(["rmdir", dir]));
      // Decimal tokens cannot collide with diff3 markers. Each token owns
      // the exact original line, including CRLF or a missing terminator.
      return fs(["overlay", dir], JSON.stringify(payload)).then(() =>
        git(["merge-file", "-p", "--diff3", "-L", "mine", "-L", "base", "-L", "incoming", ...paths],
          null, null, conflicts)).then(result => ({parts: decodeConflictParts(result.text, lines, result.code),
        clean: result.code === 0})).then(merge => cleanup().then(() => merge), error => cleanup().catch(failure => {
        console.warn("QML Playground conflict cleanup: " + failure.message);
      }).then(() => { throw error; }));
    });
  }

  function forPlugin(key) {
    const name = slot(key);
    const branch = "plugin/" + name;
    const edit = data + "/edit/" + name;
    const revisions = data + "/rev/" + name;
    const previews = data + "/preview/" + name;
    const draftPath = data + "/drafts/" + name + "/draft.json";
    const draftRef = "refs/playground/draft/" + name;
    const branchRef = "refs/heads/" + branch;
    const namesPath = data + "/names/" + name + ".json";
    const conflictPath = data + "/conflicts/" + name + ".json";
    const prefix = "upstream/" + name + "/";
    const captureRef = "refs/playground/capture/" + name;
    const cleanupRef = "refs/playground/cleanup/" + name;
    const work = (args, allow) => git(args, edit, null, allow);
    const tags = () => text(git(["tag", "--list", prefix + "*"])).then(list => list ? list.split("\n") : []);
    const revisionList = () => git(["worktree", "list", "--porcelain", "-z"]).then(result =>
      nul(result.text).filter(field => field.startsWith("worktree " + revisions + "/"))
        .map(field => field.slice("worktree ".length)));
    const unmerged = () => work(["diff", "--name-only", "--diff-filter=U", "-z"]).then(result => nul(result.text));
    const head = () => text(work(["rev-parse", "HEAD"]));
    const mergeHead = () => text(work(["rev-parse", "--verify", "--quiet", "MERGE_HEAD"], [1]));
    const hasRef = ref => git(["show-ref", "--verify", "--quiet", ref], null, null, [1])
      .then(result => result.code === 0);
    const cleanupPending = () => hasRef(cleanupRef);

    function snapshot(directory, commit) {
      // A bare-repository index dedicated to this import; never write to the install.
      return fs(["stage", data]).then(result => {
        const temporary = result.text.replace(/\n$/, "");
        const index = temporary + "/index";
        const source = args => run(["git"].concat(options, ["-C", directory,
          "--git-dir=" + repository, "--work-tree=" + directory], args), {GIT_INDEX_FILE: index});
        const cleanup = () => fs(["unlink", index + ".lock"]).then(() => fs(["unlink", index]))
          .then(() => fs(["rmdir", temporary]));
        return source(["read-tree", "--empty"])
          .then(() => source(["add", "--force", "--all", "--", "."]))
          .then(() => text(source(["write-tree"])))
          .then(commit)
          .then(hash => cleanup().then(() => hash), error => cleanup().catch(failure => {
            console.warn("QML Playground snapshot cleanup: " + failure.message);
          }).then(() => { throw error; }));
      });
    }

    const resolveRef = ref => text(git(["rev-parse", "--verify", "--quiet", ref], null, null, [1]));

    function captureAt(tip) {
      return text(git(["show", "-s", "--format=%b", tip])).then(body => {
        const receipt = captureReceipt(tip, body);
        if (!receipt)
          throw new Error("Invalid Git capture receipt: " + tip);
        return receipt;
      });
    }

    function captureTip() {
      return resolveRef(captureRef).then(tip => {
        if (!tip)
          throw new Error("Missing Git capture receipt: " + captureRef);
        return captureAt(tip);
      });
    }

    function recordCapture(directory, version, previous, id) {
      if (!/^\d+\.\d+\.\d+$/.test(version))
        return Promise.reject(new Error("Invalid installed version"));
      const tag = "refs/tags/" + prefix + version;
      const activationId = id || previous?.activationId || 0;
      return resolveRef(tag).then(tagged => {
        const message = (tagged ? "Select shipped " : "Shipped ") + version
          + "\n\nPlayground-Capture: " + version + " " + activationId;
        const commit = tree => commitTree(git, tree, previous?.tip, message);
        // Reselect the immutable tagged tree, but record a new activation in
        // the capture lineage. A synthetic selection keeps the last real ID.
        const candidate = tagged ? resolveRef(tagged + "^{tree}").then(commit) : snapshot(directory, commit);
        return candidate.then(tip => {
          const tagChange = tagged ? "verify " + tag + " " + tagged : "create " + tag + " " + tip;
          const advance = previous ? "update " + captureRef + " " + tip + " " + previous.tip
            : "create " + captureRef + " " + tip;
          const transaction = ["start", tagChange, advance, "prepare", "commit", ""].join("\n");
          return git(["update-ref", "--stdin"], null, null, null, transaction).then(() => ({tip, version, activationId}));
        });
      });
    }

    function captureUpdate(directory, version, id) {
      return captureTip().then(previous => {
        if (id === 0 ? version === previous.version : id <= previous.activationId)
          return previous;
        return recordCapture(directory, version, previous, id);
      });
    }

    const contains = hash => work(["merge-base", "--is-ancestor", hash, "HEAD"], [1]).then(result => !result.code);
    function oldestPending(tip) {
      return text(work(["rev-list", "--first-parent", "--reverse", tip, "^HEAD"]))
        .then(commits => commits.split("\n")[0]);
    }

    function readConflict() {
      return fs(["read-sidecar", conflictPath]).then(result => JSON.parse(result.text));
    }

    function writeConflict(receipt) {
      return receipt ? fs(["write-sidecar", conflictPath], JSON.stringify(receipt)) : fs(["clear-sidecar", conflictPath]);
    }

    function fileStages(rel) {
      return work(["--literal-pathspecs", "ls-files", "--unmerged", "-z", "--", rel])
        .then(result => conflictStages(result.text, rel));
    }

    function inspectConflict(rel) {
      return fileStages(rel).then(stages => {
        if (!stages)
          return null;
        // Resolution writes regular text; it cannot select a different file mode.
        if (Object.values(stages).some(entry => entry && entry.mode !== "100644"))
          throw new Error("Unsupported conflict mode");
        return Promise.all([conflictBlob(stages.mine), conflictBlob(stages.base), conflictBlob(stages.incoming)])
          .then(([mine, base, incoming]) => splitConflictFile({mine, base, incoming}));
      });
    }

    function splitConflictFile({mine, base, incoming, wholeIncoming}) {
      const canSplit = typeof mine === "string" && typeof incoming === "string" && base !== undefined;
      const parts = canSplit ? mergeText([mine, base ?? "", incoming]).then(merge => merge.parts) : Promise.resolve(null);
      return parts.then(regions => wholeIncoming ? {mine, incoming, parts: regions, wholeIncoming}
        : {mine, incoming, parts: regions});
    }

    function conflictBlob(entry) {
      if (!entry)
        return Promise.resolve(null);
      return git(["cat-file", "blob", entry.blob]).then(result => {
        const content = result.text;
        if (content.includes("\0"))
          throw new Error("Unsupported conflict text");
        // Reject replacement characters introduced by UTF-8 decoding, not ones
        // genuinely present in the input. Hash without writing any objects.
        return text(git(["hash-object", "--stdin"], null, null, null, content)).then(hash => {
          if (hash !== entry.blob)
            throw new Error("Unsupported conflict text");
          return content;
        });
      });
    }

    function resolve(rel, content) {
      return fs(["overlay", edit], JSON.stringify({[rel]: content}))
        .then(() => work(["--literal-pathspecs", "add", "--force", "--all", "--", rel])).then(unmerged);
    }

    function replayResolutions(receipt) {
      // Recheck immutable base and stage entries (including the absent side).
      return head().then(current => {
        if (current !== receipt.baseTip)
          return [];
        const replayed = [];
        return serial(receipt.resolutions, entry => fileStages(entry.rel).then(stages => {
          if (matchingResolution(stages, entry.stages))
            return resolve(entry.rel, entry.content).then(() => { replayed.push(entry); });
        })).then(() => replayed);
      });
    }

    function nextDraftId() {
      return fs(["sequence", data + "/draft-sequence-" + name]).then(result => result.text.trim());
    }

    function recoverDraft() {
      return fs(["read-sidecar", draftPath]).then(result => JSON.parse(result.text));
    }

    function recordDraft(draft) {
      return draft ? fs(["write-sidecar", draftPath], JSON.stringify(draft)) : fs(["clear-sidecar", draftPath]);
    }

    function detached(folder, hash, sequence) {
      return fs(["mkdir", folder]).then(() => fs(["sequence", data + "/" + sequence + name]))
        .then(result => {
          const dir = folder + "/" + result.text.trim() + "-" + hash.slice(0, 12);
          return git(["worktree", "add", "--detach", dir, hash]).then(() => dir);
        });
    }

    function stageDraftGeneration(draft, changes) {
      return detached(previews, draft.base, "preview-sequence-").then(dir =>
        fs(["overlay", dir], JSON.stringify(changes)).then(() => dir, error =>
          removeWorktree(dir).then(() => { throw error; })));
    }

    function stageAppliedPreview(directory) {
      return fs(["mkdir", previews]).then(() => fs(["sequence", data + "/preview-sequence-" + name]))
        .then(result => {
          const path = previews + "/applied-" + result.text.trim();
          return fs(["copy-preview", directory, path]).then(() => path);
        });
    }

    function listTree(hash, rel) {
      const args = rel === undefined ? [] : ["--", rel];
      return git(["--literal-pathspecs", "ls-tree", "-r", "--name-only", "-z", hash].concat(args))
        .then(result => nul(result.text));
    }

    function shippedPath(rel) {
      return tags().then(names => Promise.all(names.map(tag => listTree("refs/tags/" + tag, rel))))
        .then(paths => paths.some(entries => entries.length > 0));
    }

    function shippedPaths() {
      return tags().then(names => Promise.all(names.map(tag => listTree("refs/tags/" + tag))))
        .then(paths => paths.reduce((all, entries) => all.concat(entries), []));
    }

    function validateDraftChanges(draft) {
      return serial(Object.keys(draft.changes), rel => exactDraftEntry(draft.base, rel).then(entry => {
        const existed = !!entry;
        const deletion = draft.changes[rel] === null;
        // A new component cannot take a path that any shipped version owns.
        if (!deletion && existed)
          return;
        return shippedPath(rel).then(shipped => {
          if (shipped || (deletion && !existed))
            throw new Error("File belongs to a shipped version: " + rel);
        });
      }));
    }

    function exactDraftEntry(base, rel) {
      if (!validDraftPath(rel))
        throw new Error("Expected a relative plugin file path");
      // Ask for the first component as well so a file/symlink ancestor is
      // distinguishable from a path that can be created. Keep exact keys.
      return git(["--literal-pathspecs", "ls-tree", "-r", "-t", "-z", base, "--", rel.split("/")[0]])
        .then(result => {
          const entries = treeEntries(result.text);
          if (!draftPathWritable(entries, rel))
            throw new Error("Expected a regular plugin file: " + rel);
          return entries.get(rel);
        });
    }

    const hashDraftText = content => text(git(["hash-object", "--stdin"], null, null, null, content));

    function readDraftBlob(entry, allowUnsupported = false) {
      if (!entry)
        return Promise.resolve(null);
      const blob = entry.split(" ")[2];
      return git(["cat-file", "blob", blob]).then(result => {
        const content = result.text;
        if (content.includes("\0"))
          return draftBlobText(content, false, allowUnsupported);
        return hashDraftText(content).then(hash => draftBlobText(content, hash === blob, allowUnsupported));
      });
    }

    function readDraftPath(base, rel) {
      return exactDraftEntry(base, rel).then(readDraftBlob);
    }

    function compareDraft(draft, base) {
      const entries = hash => git(["ls-tree", "-r", "-t", "-z", hash]).then(result => treeEntries(result.text));
      return Promise.all([entries(draft.base), entries(base)]).then(([before, after]) =>
        ({before, after, files: draftOverlaps(before, after, draft.changes)}));
    }

    function inspectDraftConflict(draft, comparison, rel) {
      const mine = draft.changes[rel];
      const incoming = draftPathWritable(comparison.after, rel)
        ? readDraftBlob(comparison.after.get(rel), true) : Promise.resolve(undefined);
      return Promise.all([readDraftBlob(comparison.before.get(rel), true), incoming])
        .then(([base, incoming]) => ({mine, base, incoming, parts: null, wholeIncoming: {takeIncoming: true}}));
    }

    function resolveDraftPath(base, comparison, rel, choice) {
      return draftChoiceMatchesIncoming(choice, comparison, rel, hashDraftText).then(drop => {
        if (drop)
          return {drop: true};
        if (!draftPathWritable(comparison.after, rel))
          throw new Error("The new version cannot store a file at " + rel);
        const changes = {[rel]: choice};
        // A new shipped path cannot be claimed by a previously added file.
        if (!comparison.before.has(rel) && comparison.after.has(rel))
          return shippedPath(rel).then(shipped => {
            if (shipped)
              throw new Error("File belongs to a shipped version: " + rel);
            return validateDraftChanges({base, changes});
          }).then(() => ({drop: false, text: choice}));
        return validateDraftChanges({base, changes}).then(() => ({drop: false, text: choice}));
      });
    }

    function advanceLocalFork(hash) {
      return work(["merge", "--ff-only", hash]);
    }

    function draftCandidate(draft) {
      const marker = "Playground-Draft: " + draft.id + " " + draft.generation;
      return resolveRef(draftRef).then(hash => hash ? text(git(["show", "-s", "--format=%P%n%b", hash]))
        .then(body => body === draft.base + "\n" + marker ? hash : "") : "");
    }

    function saveBatch(draft) {
      return head().then(current => {
        if (current !== draft.base)
          throw new Error("The applied version changed while editing");
        return validateDraftChanges(draft);
      }).then(() => draftCandidate(draft)).then(candidate => {
        if (candidate)
          return candidate;
        return stageDraftGeneration(draft, draft.changes).then(dir => {
          const build = git(["add", "--force", "--all", "--", "."], dir)
            .then(() => git(["diff", "--cached", "--quiet"], dir, null, [1]))
            .then(result => result.code ? text(git(["write-tree"], dir)).then(tree =>
              commitTree(git, tree, draft.base, "Apply Playground changes\n\nPlayground-Draft: " + draft.id + " " + draft.generation)) : "")
            .then(hash => hash ? git(["update-ref", draftRef, hash]).then(() => hash) : "");
          return build.then(hash => removeWorktree(dir).then(() => hash), error =>
            removeWorktree(dir).then(() => { throw error; }));
        });
      });
    }

    function acceptBatch(draft, hash) {
      // The editable checkout has no draft bytes. Updating it first would let
      // the legacy restore/update path auto-publish a refused Apply.
      return head().then(current => {
        if (current === hash)
          return;
        if (current !== draft.base)
          throw new Error("The applied version changed while accepting an edit");
        return advanceLocalFork(hash);
      });
    }

    const {history, setVersionName} = versions(work, contains, namesPath, () => tags().then(tagNames =>
      Promise.all(tagNames.map(tag => text(git(["rev-parse", tag])).then(hash => [hash, tag.slice(prefix.length)])))));

    return {
      edit, revisions, head, unmerged, captureUpdate, captureTip, captureAt, cleanupPending, oldestPending,
      mergeHead, readConflict, writeConflict, fileStages, inspectConflict, resolve, replayResolutions,
      exists: () => hasRef(branchRef),
      contains,
      revisionHash: path => text(git(["rev-parse", "--verify", "HEAD"], path)),
      markCleanup: () => cleanupPending().then(marked => marked ? null
        : head().then(hash => git(["update-ref", cleanupRef, hash]))),
      create: (directory, version) => recordCapture(directory, version, null, 0).then(receipt =>
        fs(["mkdir", data + "/edit"]).then(() => git(["worktree", "add", "-b", branch, edit, receipt.tip]))
          .then(() => receipt)),
      revision: hash => detached(revisions, hash, "sequence-"),
      removeWorktree,
      stageAppliedPreview,
      retain: keep => revisionList().then(paths => serial(paths.filter(dir => !keep.includes(dir)), removeWorktree)),
      drop: () => revisionList().then(paths => serial(paths, removeWorktree))
        .then(() => git(["worktree", "list", "--porcelain", "-z"]))
        .then(result => nul(result.text).includes("worktree " + edit) ? removeWorktree(edit) : null)
        .then(() => git(["update-ref", "-d", branchRef]))
        .then(tags).then(names => serial(names, tag => git(["tag", "-d", tag])))
        .then(() => git(["update-ref", "-d", captureRef]))
        .then(() => fs(["rmdir", revisions]))
        .then(() => fs(["clear-sidecar", namesPath]))
        .then(() => writeConflict(null))
        .then(() => recordDraft(null))
        .then(() => git(["update-ref", "-d", draftRef]))
        .then(() => git(["update-ref", "-d", cleanupRef])),
      files: () => work(["ls-files", "--deduplicate", "-z"]).then(result => nul(result.text)),
      read: rel => fs(["read", edit, rel]).then(result => JSON.parse(result.text)),
      listTree, shippedPath, shippedPaths, nextDraftId, recordDraft, recoverDraft, stageDraftGeneration,
      readDraftPath, compareDraft, inspectDraftConflict, splitConflictFile, resolveDraftPath, validateDraftChanges,
      advanceLocalFork, draftCandidate, saveBatch, acceptBatch,
      save: (rel, content) => fs(["write", edit, rel], JSON.stringify(content))
        .then(() => work(["--literal-pathspecs", "add", "--force", "--", rel]))
        .then(() => work(["--literal-pathspecs", "diff", "--cached", "--quiet", "--", rel], [1]))
        .then(result => result.code ? work(["--literal-pathspecs", "commit", "-m", "Edit " + rel, "--", rel]) : null)
        .then(head),
      history, setVersionName,
      revert: hash => work(["merge-base", "--is-ancestor", hash, "HEAD"])
        .then(() => work(["restore", "--source=" + hash, "--staged", "--worktree", "--", "."]))
        .then(() => work(["commit", "--allow-empty", "-m", restoreSubject(hash)]))
        .then(head),
      merge: hash => work(["merge-base", "--is-ancestor", hash, "HEAD"], [1]).then(ancestor => {
        if (ancestor.code === 0)
          return [];
        return work(["merge", "--no-ff", "--no-edit", hash], [1]).then(result => unmerged().then(files => {
          if (result.code && !files.length)
            throw new Error(result.error || result.text.trim() || "Merge failed");
          return files;
        }));
      }),
      complete: () => work(["commit", "--no-edit"]).then(head),
      abort: () => work(["merge", "--abort"])
    };
  }

  return {init, sweepStagedRoots, forPlugin, forFile, mergeText};
}
