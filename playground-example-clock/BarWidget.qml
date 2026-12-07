// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Bar/Widgets/Clock.qml.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

Item {
  id: root

  property ShellScreen screen
  required property var pluginApi
  readonly property var layout: pluginApi.layoutFor(root)
  readonly property var widgetSettings: pluginApi.pluginSettings
  readonly property bool calendarOpen: pluginApi.panelOpenScreen !== null && pluginApi.panelOpenScreen === screen
  readonly property bool isBarVertical: layout?.barIsVertical ?? false
  readonly property real capsuleHeight: layout?.capsuleHeight ?? 0
  readonly property real barFontSize: layout?.barFontSize ?? 0
  readonly property var now: Time.now

  readonly property string clockColor: widgetSettings?.clockColor ?? "none"
  readonly property bool useCustomFont: widgetSettings?.useCustomFont ?? false
  readonly property string customFont: widgetSettings?.customFont ?? ""
  readonly property string formatHorizontal: widgetSettings?.formatHorizontal ?? "HH:mm ddd, MMM dd"
  readonly property string formatVertical: widgetSettings?.formatVertical ?? "HH mm - dd MM"
  readonly property string tooltipFormat: widgetSettings?.tooltipFormat ?? "HH:mm ddd, MMM dd"

  readonly property color textColor: root.pluginApi.theme.resolveColorKey(clockColor)

  // Content dimensions for implicit sizing
  readonly property real contentWidth: isBarVertical ? capsuleHeight : Math.round(horizontalLoader.implicitWidth + root.pluginApi.theme.margin2M)
  readonly property real contentHeight: isBarVertical ? Math.round(verticalLoader.implicitHeight + root.pluginApi.theme.margin2S) : capsuleHeight

  // Size: use implicit width/height
  // BarWidgetLoader sets explicit width/height to extend click area
  implicitWidth: contentWidth
  implicitHeight: contentHeight
  Accessible.name: pluginApi.tr("calendar")

  // Visual clock capsule - stays at content size, centered in parent
  Rectangle {
    id: visualClock
    width: root.contentWidth
    height: root.contentHeight
    anchors.centerIn: parent

    radius: root.pluginApi.theme.radiusL
    color: root.pluginApi.theme.capsuleColor
    border.color: root.pluginApi.theme.capsuleBorderColor
    border.width: root.layout?.capsuleBorderWidth ?? 0

    Item {
      id: clockContainer
      anchors.centerIn: parent

      // Horizontal
      Loader {
        id: horizontalLoader
        active: !isBarVertical
        anchors.centerIn: parent
        sourceComponent: ColumnLayout {
          anchors.centerIn: parent
          spacing: (root.layout?.showCapsule ?? false) ? -5 : -3
          Repeater {
            id: repeater
            model: I18n.locale.toString(now, formatHorizontal.trim()).split("\\n")
            NText {
              required property string modelData
              required property int index

              visible: text !== ""
              text: modelData
              family: useCustomFont && customFont ? customFont : Settings.data.ui.fontDefault
              Binding on pointSize {
                value: {
                  if (repeater.model.length == 1) {
                    // Single line: Full size
                    return barFontSize;
                  } else if (repeater.model.length == 2) {
                    // Two lines: First line is bigger than the second
                    return (index == 0) ? Math.round(barFontSize * 0.9) : Math.round(barFontSize * 0.75);
                  } else {
                    // More than two lines: Make it small!
                    return Math.round(barFontSize * 0.75);
                  }
                }
              }
              applyUiScale: false
              color: textColor
              wrapMode: Text.WordWrap
              Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
              features: ({
                           "tnum": 1
                         })
            }
          }
        }
      }

      // Vertical
      Loader {
        id: verticalLoader
        active: isBarVertical
        anchors.centerIn: parent // Now this works without layout conflicts
        sourceComponent: ColumnLayout {
          anchors.centerIn: parent
          spacing: -2
          Repeater {
            model: I18n.locale.toString(now, formatVertical.trim()).split(" ")
            delegate: NText {
              required property string modelData

              visible: text !== ""
              text: modelData
              family: useCustomFont && customFont ? customFont : Settings.data.ui.fontDefault
              pointSize: barFontSize
              applyUiScale: false
              color: textColor
              wrapMode: Text.WordWrap
              Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
              features: ({
                           "tnum": 1
                         })
            }
          }
        }
      }
    }
  }

  function openWidgetMenu(item) {
    root.pluginApi?.showContextMenu(item, () => [
    {
      "label": I18n.tr("actions.open-calendar"),
      "id": "open-calendar",
      "action": "open-calendar"
    },
    ], action => {
      if (action === "open-calendar")
        root.pluginApi.togglePanel(root.screen, item);
    });
  }

  // Build tooltip text with formatted time/date
  function buildTooltipText() {
    if (tooltipFormat && tooltipFormat.trim() !== "") {
      return I18n.locale.toString(now, tooltipFormat.trim());
    }
    // Fallback to default if no format is set
    return pluginApi.tr("calendar");
  }

  MouseArea {
    id: clockMouseArea
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onEntered: {
      if (!root.calendarOpen) {
        root.pluginApi?.showTooltip(root, buildTooltipText());
        tooltipRefreshTimer.start();
      }
    }
    onExited: {
      tooltipRefreshTimer.stop();
      root.pluginApi?.hideTooltip(root);
    }
    onClicked: mouse => {
      root.pluginApi?.hideTooltip(root);
      if (mouse.button === Qt.RightButton) {
        root.openWidgetMenu(root);
      } else {
        root.pluginApi.togglePanel(root.screen, clockMouseArea);
      }
    }
  }

  Timer {
    id: tooltipRefreshTimer
    interval: 1000
    repeat: true
    onTriggered: {
      if (clockMouseArea.containsMouse && !root.calendarOpen) {
        root.pluginApi?.updateTooltip(root, buildTooltipText());
      }
    }
  }
}
