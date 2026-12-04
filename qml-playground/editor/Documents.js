.pragma library

function empty() {
  return {tabs: [], active: null};
}

function select(state, key, file, plugin) {
  const index = state.tabs.findIndex(tab => tab.key === key && tab.file === file);
  const previous = state.tabs[index];
  if (previous && !previous.failed)
    return {state: {tabs: state.tabs, active: previous.request}, request: null};

  // This identity also distinguishes a reopened document from its earlier read.
  const request = {};
  const tab = {key, file, plugin, request, loading: true};
  const tabs = state.tabs.slice();
  tabs[index === -1 ? tabs.length : index] = tab;
  return {state: {tabs, active: request}, request};
}

function settle(state, request, result) {
  const index = state.tabs.findIndex(tab => tab.request === request && tab.loading);
  if (index === -1)
    return state;
  const tabs = state.tabs.slice();
  tabs[index] = Object.assign({}, tabs[index], {loading: false, failed: !result.ok, text: result.ok ? result.value : undefined});
  return {tabs, active: state.active};
}

function activeIndex(state) {
  return state.tabs.findIndex(tab => tab.request === state.active);
}

function removePlugin(state, key) {
  return removeTabs(state, tab => tab.key === key);
}

function removeFile(state, key, file) {
  return removeTabs(state, tab => tab.key === key && tab.file === file);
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
