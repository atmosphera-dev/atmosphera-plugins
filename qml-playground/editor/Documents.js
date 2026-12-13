.pragma library

let lastTabToken = 0;

function issueTabToken() {
  // QML can copy JS objects through QVariant; a tab's identity travels by value.
  // Keep the serial outside the tab state so closing or resetting cannot reuse it.
  return `tab:${++lastTabToken}`;
}

function sameTabToken(expected, received) {
  return typeof expected === "string" && expected !== "" && expected === received;
}

function empty() {
  return {tabs: [], active: null};
}

function select(state, key, file, plugin, revision, kind = "source", fileItem = false) {
  const index = state.tabs.findIndex(tab => tab.key === key && tab.file === file && (tab.kind ?? "source") === kind);
  const previous = state.tabs[index];
  if (previous && (!previous.failed || previous.read))
    return {state: {tabs: state.tabs, active: previous.request}, read: null};

  const request = previous?.request ?? issueTabToken();
  const read = {};
  const tab = {key, file, plugin, kind, fileItem, readOnly: kind !== "source", request, read, revision, loading: true};
  const tabs = state.tabs.slice();
  tabs[index === -1 ? tabs.length : index] = tab;
  return {state: {tabs, active: request}, read};
}

function refresh(state, revisionFor, affected, kind = "source") {
  const reads = [];
  const tabs = state.tabs.map(tab => {
    if (tab.kind !== kind)
      return tab;
    const revision = revisionFor(tab.key);
    if (tab.revision === revision && !affected?.(tab))
      return tab;
    const next = Object.assign({}, tab, {revision, read: {}});
    reads.push(next);
    return next;
  });
  return {state: reads.length ? {tabs, active: state.active} : state, reads};
}

function settle(state, read, result) {
  if (!read)
    return state;
  const index = state.tabs.findIndex(tab => tab.read === read);
  if (index === -1)
    return state;
  const tabs = state.tabs.slice();
  tabs[index] = Object.assign({}, tabs[index], {read: null, loading: false, failed: !result.ok,
    text: result.ok ? result.value : undefined, fileBase: result.fileBase});
  return {tabs, active: state.active};
}

function edit(state, request, text) {
  if (!sameTabToken(state.active, request))
    return state;
  const index = activeIndex(state);
  const tab = state.tabs[index];
  if (!tab || tab.readOnly || tab.text === undefined || tab.text === text)
    return state;
  const tabs = state.tabs.slice();
  // A refresh started before this edit can no longer replace it.
  tabs[index] = Object.assign({}, tab, {text, read: null});
  return {tabs, active: request};
}

function close(state, request) {
  return removeTabs(state, tab => sameTabToken(tab.request, request));
}

function activeIndex(state) {
  return state.tabs.findIndex(tab => sameTabToken(tab.request, state.active));
}

function removePlugin(state, key) {
  return removeTabs(state, tab => tab.key === key);
}

function removeFile(state, key, file) {
  return removeTabs(state, tab => tab.key === key && tab.file === file && !tab.readOnly);
}

function removeTabs(state, matches) {
  const index = activeIndex(state);
  const tabs = state.tabs.filter(tab => !matches(tab));
  const active = index >= 0 && matches(state.tabs[index]) ? tabs[Math.min(index, tabs.length - 1)]?.request ?? null : state.active;
  return {tabs, active};
}

function label(tabs, tab) {
  return tabs.some(other => other.file === tab.file && other.key !== tab.key) ? `${tab.plugin} / ${tab.file}` : tab.file;
}

function lineNumbers(count) {
  return Array.from({length: count}, (_, index) => index + 1).join("\n");
}

function markedLineNumbers(count, marks, colour) {
  const set = new Set(marks);
  return Array.from({length: count}, (_, index) => set.has(index + 1)
    ? `<span style="color:${colour}">${index + 1}</span>` : String(index + 1)).join("<br/>");
}

function lineOffset(text, line) {
  if (!Number.isInteger(line) || line < 1)
    return -1;
  let offset = 0;
  for (let index = 1; index < line; ++index) {
    const newline = text.indexOf("\n", offset);
    if (newline < 0)
      return -1;
    offset = newline + 1;
  }
  return offset;
}

function diagnosticTarget(tab, key, error) {
  return tab?.key === key && (!tab.readOnly || tab.kind === "neighbour") && tab.file === error?.relativeFile ? tab.request : null;
}

function inspectionTarget(tab, key, file, kind) {
  return tab?.key === key && tab.file === file && tab.kind === kind ? tab.request : null;
}

function inspectionJumpState(tab, jump) {
  if (!sameTabToken(jump.request, inspectionTarget(tab, jump.key, jump.file, jump.kind)) || tab.failed)
    return "cancel";
  return tab.text === undefined ? "wait" : "ready";
}
