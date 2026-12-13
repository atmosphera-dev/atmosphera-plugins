.pragma library

function empty() {
  return {writes: new Map(), journal: null, applying: null, feedback: null, applyFailed: false, applyError: ""};
}

function startWrite(state, file, text) {
  const write = {file, text, pending: true};
  const writes = new Map(state.writes);
  writes.set(file, write);
  return {state: Object.assign({}, state, {writes, feedback: null, applyFailed: false, applyError: ""}), write};
}

function finishWrite(state, write, result) {
  if (state.writes.get(write.file) !== write)
    return state;
  const writes = new Map(state.writes);
  if (result.ok)
    writes.delete(write.file);
  else
    writes.set(write.file, Object.assign({}, write, {pending: false}));
  return Object.assign({}, state, {writes});
}

function forgetWrite(state, file, expected) {
  if (!expected || state.writes.get(file) !== expected)
    return state;
  const writes = new Map(state.writes);
  writes.delete(file);
  return Object.assign({}, state, {writes});
}

function sameGeneration(left, right) {
  return (left?.id ?? null) === (right?.id ?? null) && (left?.generation ?? 0) === (right?.generation ?? 0);
}

function withJournal(state, journal) {
  const feedback = sameGeneration(state.journal, journal) ? state.feedback : null;
  return Object.assign({}, state, {journal, feedback});
}

function withFeedback(state, feedback) {
  return !state.writes.size && sameGeneration(state.journal, feedback.draft)
    ? Object.assign({}, state, {feedback}) : state;
}

function dirty(state, file) {
  return state.writes.has(file) || Object.prototype.hasOwnProperty.call(state.journal?.changes ?? {}, file);
}

function canApply(state, recreate = false) {
  return (!!state.journal || recreate) && state.journal?.persisted !== false && !state.writes.size && !state.applying
    && state.feedback?.ready === true;
}

function startApply(state, recreate = false) {
  return canApply(state, recreate) ? Object.assign({}, state, {applying: state.journal ?? {id: null, generation: 0},
    applyFailed: false, applyError: ""}) : state;
}

function finishApply(state, applying, result) {
  if (state.applying !== applying)
    return state;
  const applied = result.ok && sameGeneration(state.journal, applying);
  return Object.assign({}, state, {applying: null, applyFailed: !result.ok, applyError: result.error ?? "",
    journal: applied ? null : state.journal, feedback: applied ? null : state.feedback});
}

function status(state) {
  if (state.applying)
    return "editor.draft-applying";
  if (Array.from(state.writes.values()).some(write => !write.pending) || state.journal?.persisted === false)
    return "editor.draft-write-failed";
  if (state.writes.size)
    return "editor.draft-saving";
  if (state.applyFailed)
    return "editor.draft-apply-failed";
  if (!state.journal)
    return "";
  return state.feedback?.showingDraft ? "editor.draft-live" : "editor.draft-not-applied";
}
