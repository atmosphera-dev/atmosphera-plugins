// SPDX-License-Identifier: GPL-3.0-only
import QtQuick

FocusScope {
  id: root
  property string text
  property real horizontalPadding: 0
  property real verticalPadding: 0
  readonly property bool down: pointer.pressed || keyboardDown
  readonly property bool hovered: pointer.containsMouse
  readonly property bool visualFocus: activeFocus
  readonly property real implicitContentWidth: contentItem?.implicitWidth ?? 0
  readonly property real implicitContentHeight: contentItem?.implicitHeight ?? 0
  property bool keyboardDown: false
  property Item contentItem
  property Item background
  signal clicked()
  signal rightClicked()
  property bool contextMenuEnabled: false

  activeFocusOnTab: true
  Accessible.role: Accessible.Button
  Accessible.onPressAction: clicked()
  onActiveFocusChanged: if (!activeFocus) keyboardDown = false
  Keys.onPressed: event => {
    if (event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return;
    keyboardDown = true;
    event.accepted = true;
  }
  Keys.onReleased: event => {
    if (event.isAutoRepeat || !keyboardDown) return;
    if (event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return;
    keyboardDown = false;
    event.accepted = true;
    clicked();
  }

  Item {
    anchors.fill: parent
    children: root.background ? [root.background] : []
  }
  Item {
    anchors.fill: parent
    anchors.leftMargin: root.horizontalPadding
    anchors.rightMargin: root.horizontalPadding
    anchors.topMargin: root.verticalPadding
    anchors.bottomMargin: root.verticalPadding
    children: root.contentItem ? [root.contentItem] : []
  }
  MouseArea {
    id: pointer
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: root.contextMenuEnabled ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
    onPressed: mouse => {
      if (mouse.button === Qt.LeftButton)
        root.forceActiveFocus(Qt.MouseFocusReason);
    }
    onClicked: mouse => {
      if (mouse.button === Qt.RightButton)
        root.rightClicked();
      else
        root.clicked();
    }
  }
}
