// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import Quickshell

ExampleButton {
  id: root

  required property var pluginApi
  property ShellScreen screen
  readonly property var theme: pluginApi.theme
  Accessible.name: pluginApi.tr("clock")
  implicitWidth: theme.baseWidgetSize
  implicitHeight: implicitWidth
  onClicked: pluginApi.togglePanel(screen, root)

  contentItem: Text {
    anchors.centerIn: parent
    text: "◷"
    font.pointSize: root.theme.fontSizeL
    color: root.down || root.hovered ? root.theme.mOnHover : root.theme.mOnPrimary
  }
  background: Rectangle {
    anchors.fill: parent
    radius: root.theme.radiusL
    color: root.down || root.hovered ? root.theme.mHover : root.theme.mPrimary
    border.width: root.theme.borderS
    border.color: root.visualFocus || root.hovered ? root.theme.mOutline : root.theme.mPrimary
  }
}
