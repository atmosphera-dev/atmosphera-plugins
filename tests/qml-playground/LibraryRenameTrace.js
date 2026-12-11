.pragma library

function watchSave(actions, trace) {
  const rename = actions.rename;
  actions.rename = (key, commit, name, notify) => {
    trace("Save received", {commit, name});
    const pending = rename(key, commit, name, notify);
    // Observe the result without replacing the promise that LibraryCard awaits.
    pending.then(result => trace("rename result", result),
      error => trace("rename rejected", String(error)));
    return pending;
  };
  return () => { actions.rename = rename; };
}
