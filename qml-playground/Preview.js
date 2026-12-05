.pragma library

const roles = ["barWidget", "panel", "desktopWidget", "controlCenterWidget"];
const edges = ["top", "left", "right", "bottom"];

function declaration(entries) {
  return JSON.stringify(Object.keys(entries).sort().map(role => [role, entries[role]]));
}

function parts(entries) {
  const result = [];
  for (const role of roles) {
    const file = entries[role];
    if (typeof file !== "string" || !file)
      continue;
    for (const edge of role === "barWidget" ? edges : [""])
      result.push({role, file, edge});
  }
  return result;
}

function attempt(state, receipt) {
  if (!receipt || receipt.requestId !== state.requestId || receipt.viewId !== state.viewId)
    return state;
  const errors = [];
  for (const entry of receipt.entries)
    errors.push(...(entry.errors ?? []));
  return {requestId: state.requestId, viewId: state.viewId, generation: state.generation, status: receipt.outcome,
    serving: receipt.servingRevisionId, errors};
}

function draftChanges(changes, excluded) {
  const result = Object.assign(Object.create(null), changes);
  for (const path of excluded)
    delete result[path];
  return result;
}

function requestFor(staged, hostId) {
  return {root: staged.root, revisionId: staged.root.split("/").pop(), requestId: staged.generation + ":" + hostId};
}

function appliedGate(states) {
  return !states.some(state => ["loading", "failed", "refused", "cancelled"].includes(state.status));
}

function feedback(staged, states) {
  if (!states.every(state => state.generation === staged.generation))
    return null;
  const errors = states.reduce((all, state) => all.concat(state.errors), []);
  const ready = appliedGate(states);
  return {draft: staged.draft, ready, showingDraft: ready && states.some(state => state.status === "loaded"), errors};
}

function diagnostic(errors, file) {
  const own = errors.filter(error => error.relativeFile === file);
  return own.find(error => error.line > 0) ?? own[0] ?? errors[0] ?? null;
}

function noticeRows(frames) {
  const result = [];
  for (const pluginFrames of frames.values()) {
    const seen = new Set();
    for (const frame of pluginFrames.values()) {
      const notice = frame.previewNotice;
      if (notice && !seen.has(notice)) {
        seen.add(notice);
        result.push(frame.pluginName + ": " + notice);
      }
    }
  }
  return result;
}

// One staging hold plus one hold per actual M8 request. A host ack is not a
// release of a hold; the production caller hands the closure to M8 itself.
function retainRevision(prune) {
  let holds = 1;
  let sealed = false;
  function release() {
    --holds;
    if (holds === 0)
      prune();
  }
  function retain() {
    if (sealed)
      throw new Error("Preview revision already handed off");
    ++holds;
    let current = true;
    return function releaseOnce() {
      if (!current)
        return;
      current = false;
      release();
    };
  }
  function finish() {
    if (sealed)
      return;
    sealed = true;
    release();
  }
  return {retain, finish};
}
