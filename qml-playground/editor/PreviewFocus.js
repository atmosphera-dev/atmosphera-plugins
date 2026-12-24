.pragma library

// Keyboard focus is decided at the island boundary only. These functions never
// walk, change or connect to preview content; they react to the item the
// window reports as focused and to keys delivered to the island itself.

function pathToContent(item, content) {
  const path = [];
  for (let current = item; current; current = current.parent) {
    path.push(current);
    if (current === content)
      return path;
  }
  return [];
}

// Forward Tab continues after the back seat, the island's last child, so the
// focus chain never descends into preview content.
function forwardTarget(frame, backSeat) {
  const next = backSeat.nextItemInFocusChain(true);
  return next && !pathToContent(next, frame).length ? next : null;
}

// Frame Keys.onTabPressed. Other Tab chords keep the default handling.
function forwardTab(event, frame, backSeat) {
  if (event.modifiers !== Qt.NoModifier) {
    event.accepted = false;
    return;
  }
  forwardTarget(frame, backSeat)?.forceActiveFocus(Qt.TabFocusReason);
  event.accepted = true;
}

// Shift+Tab from after the island reaches the back seat before any content
// item. It never keeps focus: the island frame takes it.
function leaveBackSeat(backSeat, frame) {
  backSeat.focus = false;
  frame.forceActiveFocus(Qt.BacktabFocusReason);
}

// Any focus inside the content (forced, declared focus: true, restored by a
// scope, or reached by Tab) goes to the frame.
function redirectFocus(item, content, frame) {
  const path = pathToContent(item, content);
  if (!path.length)
    return;
  const reason = item["focusReason"];
  // Clear the remembered child of every scope before focusing the frame.
  for (const current of path)
    current.focus = false;
  frame.forceActiveFocus(reason ?? Qt.OtherFocusReason);
}
