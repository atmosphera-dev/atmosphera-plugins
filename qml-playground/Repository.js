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

function open(run, fs, data) {
  const repository = data + "/repo.git";
  const options = ["-c", "user.name=QML Playground", "-c", "user.email=playground@localhost",
    "-c", "user.useConfigOnly=true", "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgsign=false",
    "-c", "tag.gpgSign=false", "-c", "core.attributesFile=/dev/null", "-c", "core.autocrlf=false",
    "-c", "maintenance.auto=false", "-c", "gc.auto=0"];
  const git = (args, cwd, env, allow, input) => run(["git"].concat(options,
    cwd ? ["-C", cwd] : ["--git-dir=" + repository], args), env, input, allow);
  const text = promise => promise.then(result => result.text.trim());
  const init = () => run(["git"].concat(options,
    ["init", "--quiet", "--bare", "--initial-branch=unused", "--template=", repository]));

  function forPlugin(key) {
    const name = slot(key);
    const branch = "plugin/" + name;
    const edit = data + "/edit/" + name;
    const revisions = data + "/rev/" + name;
    const prefix = "upstream/" + name + "/";
    const captureRef = "refs/playground/capture/" + name;
    const cleanupRef = "refs/playground/cleanup/" + name;
    const work = (args, allow) => git(args, edit, null, allow);
    const tags = () => text(git(["tag", "--list", prefix + "*"])).then(list => list ? list.split("\n") : []);
    const revisionList = () => git(["worktree", "list", "--porcelain", "-z"]).then(result =>
      nul(result.text).filter(field => field.startsWith("worktree " + revisions + "/"))
        .map(field => field.slice("worktree ".length)));
    const removeWorktree = dir => git(["worktree", "remove", "--force", dir]);
    const unmerged = () => work(["diff", "--name-only", "--diff-filter=U", "-z"]).then(result => nul(result.text));
    const head = () => text(work(["rev-parse", "HEAD"]));
    const hasRef = ref => git(["show-ref", "--verify", "--quiet", ref], null, null, [1])
      .then(result => result.code === 0);
    const cleanupPending = () => hasRef(cleanupRef);

    function commitTree(tree, parent, message) {
      return text(git(["commit-tree", tree].concat(parent ? ["-p", parent] : [], ["-m", message])));
    }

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
        const match = /^Playground-Capture: (\d+\.\d+\.\d+) (\d+)$/.exec(body);
        const activationId = match ? Number(match[2]) : NaN;
        if (!Number.isSafeInteger(activationId))
          throw new Error("Invalid Git capture receipt: " + tip);
        return {tip, version: match[1], activationId};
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
        const commit = tree => commitTree(tree, previous?.tip, message);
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

    return {
      edit, revisions, head, unmerged, captureUpdate, captureTip, captureAt, cleanupPending,
      exists: () => hasRef("refs/heads/" + branch),
      contains: hash => work(["merge-base", "--is-ancestor", hash, "HEAD"], [1]).then(result => !result.code),
      mergeHead: () => text(work(["rev-parse", "--verify", "--quiet", "MERGE_HEAD"], [1])),
      markCleanup: () => cleanupPending().then(marked => marked ? null
        : head().then(hash => git(["update-ref", cleanupRef, hash]))),
      create: (directory, version) => recordCapture(directory, version, null, 0).then(receipt =>
        fs(["mkdir", data + "/edit"]).then(() => git(["worktree", "add", "-b", branch, edit, receipt.tip]))
          .then(() => receipt)),
      revision: hash => fs(["mkdir", revisions]).then(() => fs(["sequence", data + "/sequence-" + name]))
        .then(result => {
          const dir = revisions + "/" + result.text.trim() + "-" + hash.slice(0, 12);
          return git(["worktree", "add", "--detach", dir, hash]).then(() => dir);
        }),
      removeWorktree,
      retain: keep => revisionList().then(paths => serial(paths.filter(dir => !keep.includes(dir)), removeWorktree)),
      drop: () => revisionList().then(paths => serial(paths, removeWorktree))
        .then(() => git(["worktree", "list", "--porcelain", "-z"]))
        .then(result => nul(result.text).includes("worktree " + edit) ? removeWorktree(edit) : null)
        .then(() => git(["update-ref", "-d", "refs/heads/" + branch]))
        .then(tags).then(names => serial(names, tag => git(["tag", "-d", tag])))
        .then(() => git(["update-ref", "-d", captureRef]))
        .then(() => fs(["rmdir", revisions]))
        .then(() => git(["update-ref", "-d", cleanupRef])),
      files: () => work(["ls-files", "--deduplicate", "-z"]).then(result => nul(result.text)),
      read: rel => fs(["read", edit, rel]).then(result => JSON.parse(result.text)),
      save: (rel, content) => fs(["write", edit, rel], JSON.stringify(content))
        .then(() => work(["--literal-pathspecs", "add", "--force", "--", rel]))
        .then(() => work(["--literal-pathspecs", "diff", "--cached", "--quiet", "--", rel], [1]))
        .then(result => result.code ? work(["--literal-pathspecs", "commit", "-m", "Edit " + rel, "--", rel]) : null)
        .then(head),
      history: () => tags().then(names => Promise.all(names.map(tag =>
        text(git(["rev-parse", tag])).then(hash => [hash, tag.slice(prefix.length)]))))
        .then(shipped => work(["log", "--topo-order", "-z", "--format=%H%x00%h%x00%aI%x00%s", "HEAD"])
          .then(result => {
            const fields = nul(result.text);
            const rows = [];
            for (let i = 0; i < fields.length; i += 4) {
              const hash = fields[i];
              rows.push({commit: hash, short: fields[i + 1], date: fields[i + 2], subject: fields[i + 3],
                upstream: shipped.filter(pair => pair[0] === hash).map(pair => pair[1])});
            }
            return rows;
          })),
      revert: hash => work(["merge-base", "--is-ancestor", hash, "HEAD"])
        .then(() => work(["restore", "--source=" + hash, "--staged", "--worktree", "--", "."]))
        .then(() => work(["commit", "--allow-empty", "-m", "Restore " + hash.slice(0, 12)]))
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
      resolve: (rel, content) => fs(["write", edit, rel], JSON.stringify(content))
        .then(() => work(["--literal-pathspecs", "add", "--force", "--", rel])).then(unmerged),
      complete: () => work(["commit", "--no-edit"]).then(head),
      abort: () => work(["merge", "--abort"])
    };
  }

  return {init, forPlugin};
}
