import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  // Plugin API
  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)

  // Required plugin properties for Bar Widgets
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  // Per-screen bar properties
  readonly property string screenName: screen?.name ?? ""
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool isBarVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
  readonly property real barFontSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)

  // Settings with defaults from manifest
  readonly property string widgetIcon: pluginApi?.pluginSettings?.icon || pluginApi?.manifest?.metadata?.defaultSettings?.icon || "bookmark"

  readonly property string iconColorKey: pluginApi?.pluginSettings?.iconColor || pluginApi?.manifest?.metadata?.defaultSettings?.iconColor || "primary"

  readonly property color resolvedIconColor: root.theme.resolveColorKeyOptional(iconColorKey)

  readonly property color iconColor: mouseArea.containsMouse ? root.theme.mOnHover : (resolvedIconColor.a > 0 ? resolvedIconColor : root.theme.mOnSurface)

  // Content dimensions
  readonly property real contentWidth: root.layout?.capsuleHeight ?? root.theme.capsuleHeight
  readonly property real contentHeight: root.layout?.capsuleHeight ?? root.theme.capsuleHeight

  implicitWidth: contentWidth
  implicitHeight: contentHeight

  // Shortcut to the main service instance
  readonly property var service: pluginApi?.mainInstance

  Rectangle {
    id: visualCapsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    radius: root.theme.radiusL
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    RowLayout {
      id: content
      anchors.centerIn: parent
      spacing: root.theme.marginS

      AtmoIcon {
        icon: root.widgetIcon
        color: root.iconColor
        applyUiScale: true

        Behavior on color {
          enabled: !root.theme.isTransitioning
          ColorAnimation {
            duration: root.theme.animationFast
            easing.type: Easing.InOutQuad
          }
        }
      }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    onEntered: {
      root.pluginApi?.showTooltip?.(root, pluginApi?.tr("widget.tooltip"));
    }
    onExited: {
      root.pluginApi?.hideTooltip?.(root);
    }
    onClicked: function (mouse) {
      if (mouse.button === Qt.LeftButton) {
        pluginApi?.togglePanel(root.screen, root);
      } else if (mouse.button === Qt.RightButton) {
        root.pluginApi?.showContextMenu(root, []);
      }
    }
  }

  Component.onCompleted: {
    Logger.i("ShellProfiles", "BarWidget loaded on", screenName);
  }
}
