pragma ComponentBehavior: Bound
import QtQuick

Item {
  id: root

  required property var theme
  required property Item movementPlane
  required property real share
  required property real span
  required property real minimumX
  required property real maximumX
  readonly property real uiScale: theme.uiScaleRatio
  readonly property real splitX: span - share * span

  signal moved(real x)
  signal released()
  signal resetRequested()
  signal canceled()

  objectName: "playgroundPaneDivider"
  implicitWidth: theme.borderS
  activeFocusOnTab: visible && height > 0
  Accessible.role: Accessible.Separator
  Accessible.name: "Resize editor"
  Accessible.description: "Left and Right move it, Return resets it"

  function step(direction: int) {
    const next = Math.min(maximumX, Math.max(minimumX, splitX + direction * 24 * uiScale));
    if (next !== splitX) {
      moved(next);
      released();
    }
  }

  function cancelDrag() {
    if (!input.pressed || input.dragCanceled)
      return;
    input.dragCanceled = true;
    canceled();
  }

  Keys.onLeftPressed: root.step(-1)
  Keys.onRightPressed: root.step(1)
  Keys.onReturnPressed: {
    root.cancelDrag();
    root.resetRequested();
  }

  Rectangle {
    objectName: "playgroundPaneDividerLine"
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.alignWhenCentered: false
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    width: input.containsMouse || input.dragging ? 2 * root.theme.borderS : root.theme.borderS
    color: input.containsMouse || input.dragging ? root.theme.mPrimary : root.theme.mOutline
  }

  Rectangle {
    anchors.fill: input
    visible: root.activeFocus
    color: "transparent"
    border.width: root.theme.borderS
    border.color: root.theme.mPrimary
    radius: root.theme.radiusXS
  }

  // The layout owns the line's slot. MouseArea moves only this proxy, in
  // stable coordinates provided by the caller, without moving the slot.
  Item {
    id: dragPosition
    parent: root.movementPlane
    visible: false
  }

  MouseArea {
    id: input
    property bool dragCanceled: false
    readonly property bool dragging: drag.active && !dragCanceled
    objectName: "playgroundPaneDividerInput"
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.alignWhenCentered: false
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    width: 8 * root.uiScale
    cursorShape: Qt.SplitHCursor
    hoverEnabled: true
    drag.target: dragPosition
    drag.axis: Drag.XAxis
    drag.minimumX: root.minimumX
    drag.maximumX: root.maximumX
    drag.smoothed: false
    onPressed: {
      dragCanceled = false;
      dragPosition.x = root.splitX;
    }
    onPositionChanged: {
      if (dragging)
        root.moved(dragPosition.x);
    }
    onReleased: {
      if (dragging)
        root.released();
    }
    onCanceled: root.canceled()
    onDoubleClicked: root.resetRequested()
  }
}
