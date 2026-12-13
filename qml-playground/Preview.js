.pragma library
.import "editor/SourceMarkers.js" as SourceMarkers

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

function admittedSources(admissions) {
  const paths = new Set();
  for (const receipt of Object.values(admissions))
    if (receipt.admitted)
      for (const path of receipt.sources)
        paths.add(path);
  return Array.from(paths);
}

function inspectionSources(admissions) {
  const paths = new Set(admittedSources(admissions));
  for (const receipt of Object.values(admissions))
    if (receipt.admitted)
      for (const path of receipt.inspectionScripts ?? [])
        paths.add(path);
  return Array.from(paths);
}

function reachedNeighbour(staged, file) {
  return !!staged?.fileItem && !!staged.admissions.desktopWidget?.admitted
    && Object.prototype.hasOwnProperty.call(staged.sources, file);
}

function fileApiMarks(staged, tab) {
  return tab?.text !== undefined && staged?.sources?.[tab.file] === tab.text
    ? staged.pluginApiLines?.[tab.file] ?? [] : [];
}

function fileNoticeKind(text, neighbour, refusal, usesApi) {
  return text ? "message" : neighbour ? "neighbour" : refusal ? "refusal" : usesApi ? "plugin-api" : "";
}

function markSources(sources) {
  const changes = Object.create(null);
  const columns = Object.create(null);
  for (const [file, text] of Object.entries(sources)) {
    const marked = SourceMarkers.markSource(text, file);
    if (marked.text !== text) {
      changes[file] = marked.text;
      columns[file] = marked.lines;
    }
  }
  return {changes, columns};
}

function requestFor(staged, hostId) {
  return {root: staged.root, revisionId: staged.root.split("/").pop(), requestId: staged.generation + ":" + hostId};
}

function supportsFilePreview(host) {
  return typeof host.requestFileRevision === "function";
}

function mountRequest(host, fileItem, relativeFile, request, retain) {
  if (!fileItem) {
    host.requestRevision(request, retain());
    return true;
  }
  if (!supportsFilePreview(host))
    return false;
  host.requestFileRevision(Object.assign({relativeFile}, request), retain());
  return true;
}

function appliedGate(states) {
  return !states.some(state => ["loading", "failed", "refused", "cancelled"].includes(state.status));
}

// Qt prints the import location before the script's parse error. Only join
// adjacent frames from one attempt when the absolute target matches the draft.
function parseDiagnosticChains(errors, root) {
  const result = [];
  for (let i = 0; i < errors.length; ++i) {
    const importer = errors[i];
    const cause = errors[i + 1];
    const script = /^Script file:\/\/(\/.+) unavailable$/.exec(importer.message ?? "");
    let path;
    if (script) {
      try { path = decodeURIComponent(script[1]); } catch (error) {}
    }
    if (root && path === `${root}/${cause?.relativeFile}` && cause?.line > 0 && importer.line > 0
        && importer.relativeFile !== cause.relativeFile) {
      result.push(Object.assign({}, cause, {importer}));
      ++i;
    } else {
      result.push(importer);
    }
  }
  return result;
}

function feedback(staged, states) {
  if (!states.every(state => state.generation === staged.generation))
    return null;
  const errors = states.reduce((all, state) => all.concat(parseDiagnosticChains(
    state.errors.map(error => remapDiagnostic(staged.columns, error)), staged.root)), []);
  const ready = appliedGate(states);
  const result = {draft: staged.draft, generation: staged.generation,
    ready, showingDraft: ready && states.some(state => state.status === "loaded"), errors};
  if (staged.fileItem)
    result.fileRefusal = fileRefusalKey(staged.admissions.desktopWidget);
  if (staged.pluginApiLines)
    result.fileUsesApi = Object.values(staged.pluginApiLines).some(lines => lines.length > 0);
  return result;
}

function fileRefusalKey(admission) {
  if (!admission || admission.admitted)
    return "";
  const reason = ["window", "process", "shell-write"].includes(admission.reason) ? admission.reason : "unknown";
  return "editor.file-refusal-" + reason;
}

function remapDiagnostic(columns, error) {
  const column = SourceMarkers.unmarkColumn(columns?.[error.relativeFile]?.[error.line], error.column);
  return column === error.column ? error : Object.assign({}, error, {column});
}

function diagnosticIdentity(key, feedback) {
  // Tab bindings can rewrap the same array. Within one preview generation,
  // individual islands may still change the set of reported diagnostics.
  return key && feedback?.errors.length ? JSON.stringify([key, feedback.generation, feedback.errors]) : "";
}

function diagnostic(errors, file, isReachedNeighbour = null) {
  if (isReachedNeighbour) {
    const neighbour = errors.find(error => error.relativeFile !== file && isReachedNeighbour(error.relativeFile));
    if (neighbour)
      return neighbour;
  }
  const own = errors.filter(error => error.relativeFile === file);
  return own.find(error => error.line > 0) ?? errors.find(error => error.importer?.relativeFile === file)
    ?? own[0] ?? errors[0] ?? null;
}

function updateNotices(attempts, hostId, notice) {
  const next = new Map(attempts);
  // Move updated notices to the end without losing still-stale islands.
  next.delete(hostId);
  if (notice)
    next.set(hostId, notice);
  return next;
}

function noticeFor(attempts) {
  let latest = "";
  for (const notice of attempts.values())
    latest = `${notice.pluginName} (${notice.file}): ${notice.text}`;
  return latest;
}

// Qt's QML Promise has no finally method.
function always(promise, fn) {
  return promise.then(value => { fn(); return value; }, error => { fn(); throw error; });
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
