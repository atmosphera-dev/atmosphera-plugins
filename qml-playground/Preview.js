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
  return {requestId: state.requestId, viewId: state.viewId, status: receipt.outcome,
    serving: receipt.servingRevisionId, errors};
}

function requestFor(staged, hostId) {
  return {root: staged.root, revisionId: staged.root.split("/").pop(), requestId: staged.generation + ":" + hostId};
}

function appliedGate(states) {
  return !states.some(state => ["loading", "failed", "refused", "cancelled"].includes(state.status));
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
