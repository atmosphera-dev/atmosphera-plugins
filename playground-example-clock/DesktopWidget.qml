// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/DesktopWidgets/Widgets/DesktopClock.qml.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Modules.DesktopWidgets
import qs.Widgets

DraggableDesktopWidget {
  id: root

  required property var pluginApi
  readonly property var theme: pluginApi.theme
  // The desktop settings editor owns the placement record, not the plugin's
  // generic preference store. The native loader injects it as widgetData.
  readonly property var clockSettings: widgetData
  // A preview has no desktop viewport; its host already places the tile.
  defaultX: desktopViewport ? 100 : 0
  defaultY: desktopViewport ? 100 : 0

  readonly property var now: Time.now

  readonly property color clockTextColor: root.theme.resolveColorKey(clockColor)
  readonly property real fontSize: Math.round(root.theme.fontSizeXXXL * 2.5 * widgetScale)
  readonly property real widgetOpacity: clockSettings?.opacity ?? 1.0
  readonly property string clockStyle: clockSettings?.clockStyle ?? "digital"
  readonly property string clockColor: clockSettings?.clockColor ?? "none"
  readonly property bool useCustomFont: clockSettings?.useCustomFont ?? false
  readonly property string customFont: clockSettings?.customFont ?? ""
  readonly property string format: clockSettings?.format ?? "HH:mm\\nd MMMM yyyy"

  Accessible.name: pluginApi.tr("clock")

  readonly property real clockContentPadding: Math.round((clockStyle === "minimal" ? root.theme.marginL : root.theme.marginXL) * widgetScale)
  implicitWidth: contentLoader.item ? Math.round((contentLoader.item.implicitWidth || contentLoader.item.width || 0) + clockContentPadding * 2) : 0
  implicitHeight: contentLoader.item ? Math.round((contentLoader.item.implicitHeight || contentLoader.item.height || 0) + clockContentPadding * 2) : 0
  width: implicitWidth
  height: implicitHeight

  Component {
    id: nclockComponent
    NClock {
      now: root.now
      clockStyle: root.clockStyle
      backgroundColor: "transparent"
      clockColor: clockTextColor
      progressColor: root.theme.mPrimary
      opacity: root.widgetOpacity
      height: Math.round(fontSize * 1.9)
      width: height
      hoursFontSize: fontSize * 0.6
      minutesFontSize: fontSize * 0.4
      scaleRatio: root.widgetScale
    }
  }

  Component {
    id: minimalClockComponent
    ColumnLayout {
      spacing: -2
      opacity: root.widgetOpacity

      Repeater {
        id: clockLines

        model: I18n.locale.toString(root.now, root.format.trim()).split("\\n")
        delegate: NText {
          required property string modelData
          required property int index

          visible: text !== ""
          text: modelData
          family: root.useCustomFont && root.customFont ? root.customFont : Settings.data.ui.fontDefault
          pointSize: {
            if (clockLines.model.length == 1) {
              return Math.round(root.theme.fontSizeXXL * root.widgetScale);
            } else {
              return Math.round((index == 0) ? root.theme.fontSizeXXL * root.widgetScale : root.theme.fontSizeM * root.widgetScale);
            }
          }
          font.weight: root.theme.fontWeightBold
          color: root.clockTextColor
          wrapMode: Text.WordWrap
          Layout.alignment: Qt.AlignHCenter
        }
      }
    }
  }

  Loader {
    id: contentLoader
    anchors.centerIn: parent
    z: 2
    sourceComponent: clockStyle === "minimal" ? minimalClockComponent : nclockComponent
  }
}
