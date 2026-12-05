// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import Quickshell
import "Forecast.js" as Forecast

FocusScope {
  id: root

  required property var pluginApi
  property ShellScreen screen
  readonly property var layout: pluginApi.layoutFor(root)
  readonly property var theme: pluginApi.theme
  readonly property bool vertical: layout?.barIsVertical ?? false
  readonly property real capsule: layout?.capsuleHeight || theme.capsuleHeight
  readonly property real labelSize: layout?.barFontSize || theme.barFontSize

  readonly property string text: Forecast.now.high + "°"
  readonly property bool highlighted: pointer.containsMouse || pointer.pressed
  implicitWidth: vertical ? capsule : Math.max(capsule, contents.implicitWidth + 2 * theme.marginM)
  implicitHeight: vertical ? contents.implicitHeight + 2 * theme.marginXXS : capsule
  activeFocusOnTab: true
  Accessible.role: Accessible.Button
  Accessible.name: pluginApi.tr("Sample forecast") + ": " + text
  Accessible.onPressAction: openForecast()
  Keys.onSpacePressed: openForecast()
  Keys.onReturnPressed: openForecast()
  Keys.onEnterPressed: openForecast()

  function openForecast() { pluginApi.togglePanel(screen, root); }

  Rectangle {
    anchors.fill: parent
    radius: root.theme.radiusL
    color: root.highlighted ? root.theme.mHover : root.theme.capsuleColor
    border.width: root.activeFocus ? root.theme.borderS : (root.layout?.capsuleBorderWidth ?? 0)
    border.color: root.activeFocus ? root.theme.mPrimary : root.theme.capsuleBorderColor
  }

  GridLayout {
    id: contents
    anchors.centerIn: parent
    columns: root.vertical ? 1 : 2
    rowSpacing: root.theme.marginXXS
    columnSpacing: root.theme.marginXS

    Text {
      Layout.alignment: Qt.AlignCenter
      text: "☼"
      font.pointSize: root.labelSize
      color: root.highlighted ? root.theme.mOnHover : root.theme.mPrimary
    }

    Text {
      Layout.alignment: Qt.AlignCenter
      text: root.text
      font.pointSize: root.labelSize
      color: root.highlighted ? root.theme.mOnHover : root.theme.mOnSurface
    }
  }

  MouseArea {
    id: pointer
    anchors.fill: parent
    hoverEnabled: true
    onPressed: root.forceActiveFocus(Qt.MouseFocusReason)
    onClicked: root.openForecast()
  }
}
