// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import Quickshell

Rectangle {
  id: root

  required property var pluginApi
  readonly property var theme: pluginApi.theme
  implicitWidth: Math.max(230 * theme.uiScaleRatio, face.implicitWidth + theme.margin2XL)
  implicitHeight: face.implicitHeight + theme.margin2XL
  radius: theme.radiusL
  color: Qt.alpha(theme.mSurface, theme.opacityHeavy)
  Accessible.name: pluginApi.tr("clock")

  SystemClock {
    id: clock
    precision: SystemClock.Minutes
  }

  ColumnLayout {
    id: face
    anchors.fill: parent
    anchors.margins: root.theme.marginXL
    spacing: root.theme.marginXXS

    Text {
      Layout.fillWidth: true
      text: Qt.formatTime(clock.date, "hh:mm")
      color: root.theme.mOnSurface
      font.pixelSize: 46 * root.theme.uiScaleRatio
      font.weight: Font.Light
      font.features: ({ "tnum": 1 })
    }

    Text {
      Layout.fillWidth: true
      text: Qt.locale().toString(clock.date, "dddd, MMMM d")
      color: root.theme.mOnSurfaceVariant
      font.pointSize: root.theme.fontSizeS
      elide: Text.ElideRight
    }
  }
}
