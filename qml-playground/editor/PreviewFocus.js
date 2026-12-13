.pragma library

function pathToContent(item, content) {
  const path = [];
  for (let current = item; current; current = current.parent) {
    path.push(current);
    if (current === content)
      return path;
  }
  return [];
}

function omitTabStops(content) {
  const watched = new WeakSet();
  function watch(item) {
    if (watched.has(item))
      return;
    watched.add(item);
    item.activeFocusOnTab = false;
    item.focusPolicy = Qt.NoFocus;
    item.childrenChanged.connect(() => {
      if (pathToContent(item, content).length)
        for (const child of item.children)
          watch(child);
    });
    for (const child of item.children)
      watch(child);
  }
  watch(content);
}

function redirectFocus(item, content, frame) {
  const path = pathToContent(item, content);
  if (!path.length)
    return;
  const reason = item["focusReason"];
  if (reason === Qt.TabFocusReason || reason === Qt.BacktabFocusReason)
    return;
  // Clear the remembered child of every scope before focusing the frame.
  for (const current of path)
    current.focus = false;
  frame.forceActiveFocus(reason ?? Qt.OtherFocusReason);
}
