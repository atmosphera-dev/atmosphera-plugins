// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "Forecast.js" as Forecast

Rectangle {
  id: root

  required property var pluginApi
  readonly property var layout: pluginApi.layoutFor(root)
  readonly property var theme: pluginApi.theme
  readonly property real contentPreferredWidth: Math.min(260 * theme.uiScaleRatio, layout?.workArea?.width || Infinity)
  readonly property real contentPreferredHeight: tile.implicitHeight + theme.margin2XL
  implicitWidth: contentPreferredWidth
  implicitHeight: contentPreferredHeight
  radius: theme.radiusL
  color: theme.mSurface

  ColumnLayout {
    id: tile
    anchors.fill: parent
    anchors.margins: root.theme.marginXL
    spacing: root.theme.marginM

    Text {
      Layout.fillWidth: true
      text: root.pluginApi.tr("Sample forecast")
      font.pointSize: root.theme.fontSizeM
      font.weight: root.theme.fontWeightSemiBold
      color: root.theme.mOnSurface
      elide: Text.ElideRight
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: root.theme.marginS

      Text {
        text: "☼"
        font.pointSize: root.theme.fontSizeXXXL
        color: root.theme.mPrimary
      }

      Text {
        text: Forecast.now.high + "°"
        color: root.theme.mOnSurface
        font.pixelSize: 34 * root.theme.uiScaleRatio
        font.weight: Font.Light
      }

      Text {
        Layout.fillWidth: true
        text: root.pluginApi.tr(Forecast.now.condition)
        color: root.theme.mOnSurfaceVariant
        font.pointSize: root.theme.fontSizeS
        elide: Text.ElideRight
      }
    }

    RowLayout {
      Layout.fillWidth: true
      uniformCellSizes: true
      spacing: root.theme.marginS

      Repeater {
        model: Forecast.days

        delegate: ColumnLayout {
          id: day
          required property var modelData
          Layout.fillWidth: true
          spacing: root.theme.marginXXS

          Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: Qt.locale().standaloneDayName(day.modelData.weekday, Locale.ShortFormat)
            color: root.theme.mOnSurfaceVariant
            font.pointSize: root.theme.fontSizeXS
            elide: Text.ElideRight
          }

          Text {
            Layout.alignment: Qt.AlignHCenter
            text: day.modelData.high + "°"
            color: root.theme.mOnSurface
            font.pointSize: root.theme.fontSizeM
            font.weight: root.theme.fontWeightMedium
          }
        }
      }
    }
  }
}
