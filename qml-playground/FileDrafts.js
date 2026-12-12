.pragma library

function classify(accepted, disk) {
  if (disk.content === null)
    return "missing";
  return accepted?.content === disk.content ? "unchanged" : "outside";
}

function draftBase(draft, accepted) {
  // Journals from before disk watching were always based on history HEAD.
  return draft?.base ?? accepted.hash;
}

function sameDraft(left, right) {
  return (left?.id ?? null) === (right?.id ?? null)
    && (left?.generation ?? 0) === (right?.generation ?? 0)
    && (left?.base ?? null) === (right?.base ?? null);
}

function intentOutcome(intent, disk) {
  if (intent.path === disk.path) {
    if (intent.after === disk.hash)
      return "finish";
    if (intent.before === disk.hash)
      return "discard";
  }
  return "unmatched";
}

function mergedText(merge) {
  return merge.clean ? merge.parts.map(part => part.text).join("") : null;
}

function matchesConflict(receipt, disk, draft) {
  return receipt?.path === disk.path && receipt.disk === disk.hash && sameDraft(receipt.draft, draft);
}

function conflictStatus(receipt, file) {
  return receipt ? {kind: "file", incomingTip: receipt.tip, waiting: receipt.waiting,
    renewed: receipt.renewed, missing: receipt.disk === null, files: receipt.resolved === undefined ? [file] : []} : null;
}

function open(fs, dataDir, item, placement, repo, mergeText) {
  const folder = dataDir + "/files/" + item.key;

  function read(name) {
    return fs(["read-sidecar", folder + "/" + name]).then(result => JSON.parse(result.text));
  }

  function persist(name, value) {
    const path = folder + "/" + name;
    return value === null ? fs(["clear-sidecar", path]) : fs(["write-sidecar", path], JSON.stringify(value));
  }

  function recover() { return read("draft"); }
  function clear() { return persist("draft", null); }

  function disk(rearm) {
    return placement().then(path => {
      rearm?.(path);
      return fs(["user-file-snapshot", path]).then(result => Object.assign({path}, JSON.parse(result.text)));
    });
  }

  function acceptForgotten(snapshot) {
    return persist("forgotten", {hash: "disk:" + snapshot.hash, content: snapshot.content});
  }

  function accepted() {
    return repo.snapshot().then(snapshot => snapshot || read("forgotten"));
  }

  function baseSnapshot(hash, current) {
    if (hash === current.hash)
      return Promise.resolve(current);
    if (hash.startsWith("disk:"))
      return read("forgotten").then(snapshot => {
        if (snapshot?.hash !== hash)
          throw new Error("The file draft base is unavailable");
        return snapshot;
      });
    return repo.blob(hash).then(content => ({hash, content}));
  }

  function document(draft) {
    return accepted().then(current => {
      if (!current)
        throw new Error("No accepted file version");
      return baseSnapshot(draftBase(draft, current), current).then(base => ({base,
        text: draft?.changes[item.name] ?? current.content}));
    });
  }

  function nextSequence() {
    return fs(["sequence", folder + "/sequence"]).then(result => result.text.trim());
  }

  function saveDraft(previous, base, content, acceptedContent) {
    if (acceptedContent === content)
      return previous ? clear().then(() => null) : Promise.resolve(null);
    const id = previous ? Promise.resolve(previous.id) : nextSequence();
    return id.then(value => {
      const draft = {id: value, generation: (previous?.generation || 0) + 1, base, changes: {[item.name]: content}};
      return persist("draft", draft).then(() => draft);
    });
  }

  function reconcile(draft, previous, current) {
    if (!draft)
      return Promise.resolve({draft: null, clash: false});
    const mine = draft.changes[item.name];
    const base = draftBase(draft, previous);
    if (mine === current.content)
      return clear().then(() => ({draft: null, clash: false, replaced: true}));
    if (base === current.hash)
      return Promise.resolve({draft, clash: false});
    return baseSnapshot(base, previous).then(snapshot => mergeText([mine, snapshot.content, current.content])).then(merge => {
      const text = mergedText(merge);
      if (text === null) {
        // Keep the old base addressable even after the incoming bytes are
        // recorded as the newest disk version.
        const pinned = draft.base ? Promise.resolve(draft) : saveDraft(draft, base, mine, current.content);
        return pinned.then(saved => ({draft: saved, clash: true}));
      }
      return saveDraft(draft, current.hash, text, current.content).then(saved => ({draft: saved,
        clash: false, replaced: text !== mine}));
    });
  }

  function capture(snapshot) {
    return Promise.all([accepted(), recover()]).then(([current, draft]) => {
      const kind = classify(current, snapshot);
      if (kind === "missing")
        return {kind, draft, clash: !!draft && draftBase(draft, current) !== current.hash};
      if (kind === "unchanged")
        return reconcile(draft, current, current).then(result => Object.assign({kind}, result));
      const history = repo.create(() => snapshot.content);
      return history.then(() => repo.prepareSave(snapshot.content, true)).then(candidate => {
        const next = {hash: candidate.hash, content: snapshot.content};
        return reconcile(draft, current ?? next, next).then(result => repo.accept(candidate)
          .then(() => Object.assign({kind}, result)));
      });
    });
  }

  function write(content, observed) {
    return Promise.all([recover(), accepted()]).then(([previous, current]) => {
      if (!current)
        throw new Error("No accepted file version");
      const base = observed ?? current;
      if (base.hash === current.hash || content === current.content)
        return saveDraft(previous, current.hash, content, current.content)
          .then(draft => ({draft, clash: false}));
      return mergeText([content, base.content, current.content]).then(merge => {
        const text = mergedText(merge);
        return saveDraft(previous, text === null ? base.hash : current.hash, text ?? content, current.content)
          .then(draft => ({draft, clash: text === null, replaced: text !== null && text !== content}));
      });
    });
  }

  function stage(draft) {
    const revisions = folder + "/rev";
    return document(draft).then(({text}) => fs(["mkdir", revisions]).then(nextSequence)
      .then(number => {
        const path = revisions + "/" + number;
        return fs(["mkdir", path]).then(() => fs(["write", path, item.name], JSON.stringify(text)))
          .then(() => path, error => fs(["remove-preview", path]).then(() => { throw error; }));
      }));
  }

  function finishWrite(intent) {
    return repo.accept(intent.candidate).then(() => recover()).then(draft => {
      if (!draft || !sameDraft(draft, intent.draft))
        return null;
      if (!intent.keepDraft)
        return clear();
      // Go back still leaves an unapplied draft in the editor, but the bytes
      // we intentionally restored are its new applied base, not an outside edit.
      return repo.blob(intent.candidate.hash).then(content =>
        saveDraft(draft, intent.candidate.hash, draft.changes[item.name], content));
    }).then(() => persist("write-intent", null));
  }

  function recoverWrite(snapshot) {
    return read("write-intent").then(intent => {
      if (!intent)
        return false;
      switch (intentOutcome(intent, snapshot)) {
      case "finish": return finishWrite(intent).then(() => true);
      case "discard": return persist("write-intent", null).then(() => false);
      default:
        // Without disk proof, only a landed history ref proves this write.
        // Otherwise keep the draft for ordinary outside-change reconciliation.
        return repo.head().then(head => head === intent.candidate.hash
          ? finishWrite(intent).then(() => true)
          : persist("write-intent", null).then(() => false));
      }
    });
  }

  function publish(snapshot, candidate, content, draft, keepDraft = false) {
    return fs(["user-file-digest", folder], JSON.stringify(content)).then(result => {
      const intent = {path: snapshot.path, before: snapshot.hash, after: JSON.parse(result.text), candidate, draft, keepDraft};
      function refused(error) {
        return persist("write-intent", null).then(() => { throw error; });
      }
      return persist("write-intent", intent).then(() => placement().then(path => {
        if (path !== intent.path)
          return refused(new Error("The file destination changed"));
        return fs(["write-user-file", item.path, path], JSON.stringify({content, before: intent.before}))
          .then(response => {
            const refusal = JSON.parse(response.text).refused;
            return refusal ? refused(new Error(refusal)) : finishWrite(intent);
          });
      }, refused));
    });
  }

  function readConflict() { return read("disk-conflict"); }
  function writeConflict(receipt) { return persist("disk-conflict", receipt); }

  function syncConflict(snapshot, {draft, clash}) {
    return readConflict().then(previous => {
      if (!clash)
        return previous ? writeConflict(null).then(() => null) : null;
      if (matchesConflict(previous, snapshot, draft))
        return previous;
      const renewed = !!previous && (previous.path !== snapshot.path || previous.disk !== snapshot.hash || previous.renewed);
      const identity = {base: draft.base, id: draft.id, generation: draft.generation};
      return nextSequence().then(sequence => {
        const receipt = {tip: "disk-" + sequence, base: draft.base, draft: identity, path: snapshot.path,
          disk: snapshot.hash, waiting: !!previous || snapshot.hash === null, renewed};
        return writeConflict(receipt).then(() => receipt);
      });
    });
  }

  function inspectConflict(receipt, draft, incoming) {
    const mine = draft.changes[item.name];
    return accepted().then(current => baseSnapshot(receipt.base, current)).then(base =>
      mergeText([mine, base.content, incoming])).then(({parts}) => ({mine, incoming, parts, choices: receipt.choices}));
  }

  return {recover, clear, disk, accepted, acceptForgotten, document, capture, write, stage, recoverWrite, publish,
    readConflict, writeConflict, syncConflict, inspectConflict};
}
