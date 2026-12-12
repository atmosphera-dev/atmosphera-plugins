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

function intentOutcome(intent, disk, head) {
  if (intent.candidate && head === intent.candidate.hash)
    return "finish";
  if (intent.metadataOnly)
    return "discard";
  if (intent.path === disk.path) {
    if (intent.after === disk.hash)
      return "finish";
    if (intent.before === disk.hash)
      return "discard";
  }
  return "unmatched";
}

function shouldRefreshCapture(previous, accepted, change, written) {
  return previous !== accepted || change.replaced || written;
}

function mergedText(merge) {
  return merge.clean ? merge.parts.map(part => part.text).join("") : null;
}

function matchesConflict(receipt, disk, draft) {
  return receipt?.path === disk.path && receipt.disk === disk.hash && sameDraft(receipt.draft, draft);
}

function matchesExchangeConflict(receipt, disk, draft) {
  return receipt?.incoming && receipt.path === disk.path && receipt.disk === disk.hash
    && (receipt.waiting || sameDraft(receipt.draft, draft));
}

function conflictStatus(receipt, file) {
  return receipt ? {kind: "file", incomingTip: receipt.tip, waiting: receipt.waiting,
    renewed: receipt.renewed, duringWrite: !!receipt.incoming, missing: receipt.disk === null,
    files: receipt.resolved === undefined ? [file] : []} : null;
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
      return (rearm ? rearm(path) : Promise.resolve()).then(() =>
        fs(["user-file-snapshot", path]).then(result => Object.assign({path}, JSON.parse(result.text))));
    });
  }

  function acceptForgotten(snapshot) {
    return digest(snapshot.content).then(hash =>
      persist("forgotten", {hash: "disk:" + hash, content: snapshot.content}));
  }

  function accepted() {
    return repo.snapshot().then(snapshot => snapshot || read("forgotten"));
  }

  function forget(captureFile) {
    return captureFile().then(({snapshot}) => snapshot.content === null ? accepted() : snapshot)
      .then(acceptForgotten).then(repo.forget).then(() => writeConflict(null));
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

  function reconcile(draft, current, base = draftBase(draft, current)) {
    if (!draft)
      return Promise.resolve({draft: null, clash: false});
    const mine = draft.changes[item.name];
    if (mine === current.content)
      return clear().then(() => ({draft: null, clash: false, replaced: true}));
    if (base === current.hash)
      return Promise.resolve({draft, clash: false});
    return baseSnapshot(base, current).then(snapshot => mergeText([mine, snapshot.content, current.content])).then(merge => {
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

  function finishOutside(receipt) {
    return repo.accept(receipt.candidate).then(() => Promise.all([accepted(), recover()])).then(([current, draft]) =>
      reconcile(draft, current, sameDraft(draft, receipt.draft) ? receipt.base : draftBase(draft, current))
        .then(change => persist("outside-reconciliation", null).then(() => ({current, change}))));
  }

  function recoverOutside() {
    return read("outside-reconciliation").then(receipt => receipt ? finishOutside(receipt) : null);
  }

  function capture(snapshot, returning = false) {
    return recoverOutside().then(recovered => Promise.all([recovered?.current ?? accepted(), recover()])
      .then(([current, draft]) => {
      const kind = returning && snapshot.content !== null ? "outside" : classify(current, snapshot);
      if (kind === "missing")
        return {kind, draft, clash: false};
      if (kind === "unchanged")
        return readConflict().then(previous => matchesExchangeConflict(previous, snapshot, draft)
          ? {kind, draft, clash: true}
          : Promise.resolve(recovered?.change ?? reconcile(draft, current)).then(result => Object.assign({kind}, result)));
      return repo.create(() => snapshot.content).then(() => repo.prepareSave(snapshot.content, true)).then(candidate => {
        const receipt = {candidate, draft, base: draftBase(draft, current ?? candidate)};
        return persist("outside-reconciliation", receipt).then(() => finishOutside(receipt))
          .then(({change}) => Object.assign({kind}, change));
      });
    }));
  }

  function write(content, observed) {
    return recoverOutside().then(() => Promise.all([recover(), accepted()])).then(([previous, current]) => {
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
    });
  }

  function clearCompletedConflict(tip) {
    return tip ? readConflict().then(previous => previous?.tip === tip ? writeConflict(null) : null) : Promise.resolve();
  }

  function inspectExchange(intent) {
    return fs(["inspect-user-exchange", intent.path], JSON.stringify(intent.exchange)).then(result => JSON.parse(result.text));
  }

  function prepareExchange(intent) {
    return inspectExchange(intent).then(displaced => {
      if (!displaced)
        return null;
      const textRace = displaced.kind === "text" && displaced.hash !== intent.before;
      const versions = textRace ? repo.prepareExchange(intent.candidate, displaced.content)
        : Promise.resolve({candidate: intent.candidate});
      return versions.then(result => {
        const exchangeResult = Object.assign(result, displaced.kind === "text"
          ? {cleanup: {hash: displaced.hash, inode: displaced.inode}} : {retained: displaced.path});
        return persist("write-intent", Object.assign({}, intent, {exchangeResult})).then(() => exchangeResult);
      });
    });
  }

  function confirmRaceConflict(intent, result) {
    if (!result.incoming)
      return clearCompletedConflict(intent.conflict);
    // Do not expose a displaced save as the current conflict once another
    // save or a placement change has superseded the actual installation.
    return disk().then(latest => {
      if (latest.path !== intent.path || latest.hash !== intent.after)
        return clearCompletedConflict(intent.conflict);
      return Promise.all([readConflict(), recover()]).then(([previous, draft]) => {
        if (previous?.incoming === result.incoming && previous.yours === result.candidate.hash)
          return previous;
        return nextSequence().then(sequence => writeConflict({tip: "disk-" + sequence,
          path: intent.path, disk: intent.after, incoming: result.incoming, yours: result.candidate.hash,
          draft, keepDraft: intent.keepDraft, waiting: false, renewed: !!previous}));
      });
    });
  }

  function retainedExchange() {
    return read("retained-exchange").then(saved => saved?.paths ?? (saved?.path ? [saved.path] : []));
  }

  function recordExchangeCleanup(outcome) {
    if (outcome.outcome === "removed" || outcome.outcome === "missing")
      return Promise.resolve();
    if (outcome.outcome !== "retained" || !outcome.path)
      throw new Error("Expected an exchange cleanup outcome");
    return retainedExchange().then(paths => paths.includes(outcome.path) ? null
      : persist("retained-exchange", {paths: paths.concat(outcome.path)}));
  }

  function completeExchange(intent, result) {
    return finishWrite(Object.assign({}, intent, {candidate: result.candidate}))
      .then(() => confirmRaceConflict(intent, result)).then(() => result.retained
        ? {outcome: "retained", path: result.retained}
        : fs(["clear-user-exchange", intent.path], JSON.stringify({proof: intent.exchange, cleanup: result.cleanup}))
          .then(response => JSON.parse(response.text)))
      .then(recordExchangeCleanup)
      .then(() => persist("write-intent", null)).then(() => true);
  }

  function recoverExchange() {
    return read("write-intent").then(intent => {
      if (!intent?.exchange)
        return false;
      const prepared = intent.exchangeResult ? Promise.resolve(intent.exchangeResult) : prepareExchange(intent);
      return prepared.then(result => result ? completeExchange(intent, result) : false);
    });
  }

  function recoverWrite(snapshot) {
    return read("write-intent").then(intent => {
      if (!intent)
        return false;
      return repo.head().then(head => intentOutcome(intent, snapshot, head) === "finish"
        ? finishWrite(intent).then(() => clearCompletedConflict(intent.conflict))
          .then(() => persist("write-intent", null)).then(() => true)
        : persist("write-intent", null).then(() => false));
    });
  }

  function digest(content) {
    return fs(["user-file-digest", folder], JSON.stringify(content)).then(result => JSON.parse(result.text));
  }

  function publishMetadata(intent) {
    return disk().then(latest => {
      if (latest.path !== intent.path)
        throw new Error("The file destination changed");
      if (latest.hash !== intent.before)
        throw new Error("The file changed on disk");
      const journaled = intent.conflict !== undefined;
      const record = journaled ? persist("write-intent", Object.assign({}, intent, {metadataOnly: true}))
        : Promise.resolve();
      return record.then(() => repo.accept(intent.candidate)).then(() => finishWrite(intent)
        .then(() => clearCompletedConflict(intent.conflict))
        .then(() => journaled ? persist("write-intent", null) : null)
        .then(() => ({}), error => ({error})));
    });
  }

  function publish(snapshot, candidate, content, draft, keepDraft = false, conflict = undefined) {
    return digest(content).then(after => {
      const intent = {path: snapshot.path, before: snapshot.hash, after, candidate, draft, keepDraft, conflict};
      if (intent.before === intent.after)
        return publishMetadata(intent);
      function refused(error) {
        return persist("write-intent", null).then(() => { throw error; });
      }
      return persist("write-intent", intent).then(() => placement().then(path => {
        if (path !== intent.path)
          return refused(new Error("The file destination changed"));
        return fs(["write-user-file", item.path, path], JSON.stringify({content, before: intent.before, intent,
          journal: folder + "/write-intent"}))
          .then(response => {
            const refusal = JSON.parse(response.text).refused;
            if (refusal)
              return refused(new Error(refusal));
            return recoverExchange().then(written => written ? null : finishWrite(intent)
              .then(() => persist("write-intent", null))).then(() => ({}), error => ({error}));
          }, error => read("write-intent").then(saved => !saved?.exchange ? Promise.reject(error)
            : inspectExchange(saved).then(proven => {
              if (!proven)
                throw error;
              return recoverExchange().then(() => ({}), failure => ({error: failure}));
            })));
      }, refused));
    });
  }

  function readConflict() { return read("disk-conflict"); }
  function writeConflict(receipt) { return persist("disk-conflict", receipt); }

  function syncConflict(snapshot, {draft, clash}) {
    return readConflict().then(previous => {
      if (matchesExchangeConflict(previous, snapshot, draft))
        return previous;
      if (!clash || snapshot.hash === null)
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

  function resumeConflict(receipt, draft) {
    const resumed = Object.assign({}, receipt, {waiting: false});
    if (resumed.incoming) {
      resumed.draft = draft;
      resumed.draftYours = !!draft;
      delete resumed.choices;
      delete resumed.resolved;
    }
    return writeConflict(resumed).then(() => resumed);
  }

  function inspectConflict(receipt, draft, incoming) {
    if (receipt.incoming)
      return Promise.all([receipt.draftYours ? draft.changes[item.name] : repo.blob(receipt.yours),
        repo.blob(receipt.incoming)]).then(([mine, theirs]) =>
        ({mine, incoming: theirs, parts: [{mine, incoming: theirs}], choices: receipt.choices}));
    const mine = draft.changes[item.name];
    return accepted().then(current => baseSnapshot(receipt.base, current)).then(base =>
      mergeText([mine, base.content, incoming])).then(({parts}) => ({mine, incoming, parts, choices: receipt.choices}));
  }

  return {recover, clear, disk, accepted, acceptForgotten, forget, document, capture, write, stage, recoverExchange,
    recoverWrite, publish, retainedExchange, readConflict, writeConflict, syncConflict, resumeConflict, inspectConflict};
}
