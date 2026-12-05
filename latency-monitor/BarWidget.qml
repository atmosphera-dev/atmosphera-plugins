import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)

  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  readonly property string screenName: screen?.name ?? ""
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
  readonly property real barFontSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)

  readonly property var mainInstance: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  readonly property var hosts: mainInstance?.hosts ?? []
  readonly property var displayHost: mainInstance?.displayHost ?? null
  readonly property string status: mainInstance?.status ?? "unknown"
  readonly property int thresholdGood: mainInstance?.thresholdGood ?? 20
  readonly property int thresholdWarn: mainInstance?.thresholdWarning ?? 70
  readonly property int showHostName: mainInstance?.showHostName ?? false

  readonly property string displayText: {
    if (!displayHost)
      return "—";
    if (displayHost.timedOut)
      return displayHost?.name;
    const a = displayHost.avg10m >= 0 ? displayHost.avg10m : displayHost.lastRtt >= 0 ? displayHost.lastRtt : -1;
    if (a < 0)
      return showHostName ? displayHost.name : "...";
    const ms = Math.round(a) + "ms";
    return showHostName ? `${displayHost.name} ${ms}` : ms;
  }

  readonly property string verticalLine1: {
    if (!displayHost)
      return "—";
    return showHostName ? displayHost.name : (displayHost.timedOut ? "✕" : "…");
  }

  readonly property string verticalLine2: {
    if (!displayHost || displayHost.timedOut)
      return "";
    const a = displayHost.avg10m >= 0 ? displayHost.avg10m : displayHost.lastRtt;
    return a >= 0 ? Math.round(a) + "ms" : "";
  }

  readonly property color statusColor: {
    switch (status) {
    case "good":
      return mainInstance?.colorGood ?? root.theme.mOnSurface;
    case "warning":
      return mainInstance?.colorWarning ?? root.theme.mOnSurface;
    case "critical":
      return mainInstance?.colorCritical ?? root.theme.mOnSurface;
    default:
      return root.theme.mOnSurface;
    }
  }

  readonly property int cycleTotal: {
    const base_ms = (mainInstance?.intervalSeconds || 5) * 1000;
    let animation_factor = 1;

    switch (root.status) {
    case "critical":
      animation_factor = 10;
      break;
    case "warning":
      animation_factor = 5;
      break;
    default:
      animation_factor = 1;
      break;
    }

    return Math.round(base_ms / animation_factor);
  }

  readonly property int pulseSpeed: {
    switch (root.status) {
    case "critical":
      return root.theme.animationFast;
    case "warning":
      return root.theme.animationNormal;
    default:
      return root.theme.animationSlowest;
    }
  }

  readonly property int pauseDuration: Math.max(0, cycleTotal - (pulseSpeed * 2))

  readonly property string tooltipText: {
    if (hosts.length === 0)
      return pluginApi?.tr("widget.tooltip.noData");
    if (!showHostName)
      return displayHost?.name;
    return hosts.map(h => {
      const a = h.avg10m >= 0 ? Math.round(h.avg10m) + "ms" : h.timedOut ? pluginApi?.tr("widget.timedOut") : "…";
      return `${h.name}: ${a}`;
    }).join("\n");
  }

  readonly property real iconSize: root.theme.toOdd(capsuleHeight * 0.55)

  readonly property real contentWidth: {
    if (isVertical)
      return capsuleHeight;
    return iconSize + root.theme.marginS + labelText.implicitWidth + root.theme.marginM;
  }
  readonly property real contentHeight: isVertical ? capsuleHeight * 2 : capsuleHeight

  implicitWidth: contentWidth
  implicitHeight: contentHeight

  Rectangle {
    id: capsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    radius: root.theme.radiusL
    color: root.theme.capsuleColor
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    Behavior on color {
      ColorAnimation {
        duration: root.theme.animationFast
      }
    }
    Behavior on border.color {
      ColorAnimation {
        duration: root.theme.animationFast
      }
    }

    RowLayout {
      anchors.fill: parent
      spacing: root.theme.marginS
      visible: !isVertical

      Rectangle {
        width: root.theme.toOdd(root.iconSize * 0.55)
        height: width
        radius: width / 2
        color: root.statusColor
        Layout.alignment: Qt.AlignVCenter
        Layout.leftMargin: root.theme.marginS

        SequentialAnimation on opacity {
          running: mainInstance?.animations || root.status == "critical"
          loops: Animation.Infinite

          NumberAnimation {
            to: 0.25
            duration: root.pulseSpeed
            easing.type: Easing.OutQuad
          }
          NumberAnimation {
            to: 1.0
            duration: root.pulseSpeed
            easing.type: Easing.InQuad
          }
          PauseAnimation {
            duration: root.pauseDuration
          }
        }
      }

      NText {
        id: labelText
        text: root.displayText
        pointSize: root.barFontSize
        applyUiScale: false
        color: root.statusColor
        Layout.alignment: Qt.AlignVCenter
        Behavior on color {
          ColorAnimation {
            duration: 300
          }
        }
      }
    }

    ColumnLayout {
      anchors.centerIn: parent
      spacing: root.theme.marginXS
      visible: isVertical

      Rectangle {
        width: root.theme.toOdd(root.capsuleHeight * 0.28)
        height: width
        radius: width / 2
        color: root.statusColor
        Layout.alignment: Qt.AlignHCenter

        SequentialAnimation on opacity {
          running: root.status === "critical"
          loops: Animation.Infinite
          NumberAnimation {
            to: 0.25
            duration: 600
          }
          NumberAnimation {
            to: 1.0
            duration: 600
          }
        }
      }

      NText {
        text: root.verticalLine1
        pointSize: root.barFontSize * 0.7
        applyUiScale: false
        font.weight: Font.Medium
        color: root.statusColor
        Layout.alignment: Qt.AlignHCenter
        Behavior on color {
          ColorAnimation {
            duration: 300
          }
        }
      }

      NText {
        text: root.verticalLine2
        pointSize: root.barFontSize * 0.8
        applyUiScale: false
        opacity: 0.75
        color: root.statusColor
        visible: root.verticalLine2 !== ""
        Layout.alignment: Qt.AlignHCenter
      }
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton

      onClicked: mouse => {
        if (mouse.button === Qt.LeftButton) {
          if (pluginApi)
            pluginApi.openPanel(root.screen, root);
        } else if (mouse.button === Qt.RightButton) {
          root.openWidgetMenu();
        }
      }

      onEntered: root.pluginApi?.showTooltip?.(root, tooltipText)
      onExited: root.pluginApi?.hideTooltip?.(root)
    }
  }

  function openWidgetMenu() {
    pluginApi?.showContextMenu(root, () => [
      {
        "label": pluginApi?.tr("menu.openPanel"),
        "id": "open",
        "icon": "cloud"
      }
    ], action => {
      if (action === "open") {
        pluginApi.openPanel(root.screen, root);
      }
    });
  }
}
