// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Bar/Widgets/Clock.qml.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

ExampleButton {
  id: root

  required property var pluginApi
  property ShellScreen screen
  readonly property var layout: pluginApi.layoutFor(root)
  readonly property var theme: pluginApi.theme
  readonly property bool vertical: layout?.barIsVertical ?? false
  readonly property real capsule: layout?.capsuleHeight || theme.capsuleHeight

  text: vertical ? Qt.formatTime(clock.date, "hh\nmm") : Qt.formatTime(clock.date, "hh:mm")
  Accessible.name: pluginApi.tr("calendar")
  horizontalPadding: vertical ? 0 : theme.marginM
  verticalPadding: theme.marginXXS
  implicitWidth: vertical ? capsule : Math.max(capsule, implicitContentWidth + 2 * horizontalPadding)
  implicitHeight: vertical ? implicitContentHeight + 2 * verticalPadding : capsule
  onClicked: pluginApi.togglePanel(screen, root)

  SystemClock {
    id: clock
    precision: SystemClock.Minutes
  }

  contentItem: Text {
    anchors.fill: parent
    text: root.text
    color: root.down || root.hovered ? root.theme.mOnHover : root.theme.mOnSurface
    font.pointSize: root.layout?.barFontSize || root.theme.barFontSize
    font.features: ({ "tnum": 1 })
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
  }

  background: Rectangle {
    anchors.fill: parent
    radius: root.theme.radiusL
    color: root.down || root.hovered ? root.theme.mHover : root.theme.capsuleColor
    border.width: root.visualFocus ? root.theme.borderS : (root.layout?.capsuleBorderWidth ?? 0)
    border.color: root.visualFocus ? root.theme.mPrimary : root.theme.capsuleBorderColor
  }
}
