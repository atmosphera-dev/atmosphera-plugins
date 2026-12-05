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

  // Bar positioning properties
  readonly property string screenName: screen ? screen.name : ""
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real barHeight: root.layout?.barHeight ?? root.theme.getBarHeightForScreen(screenName)
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
  readonly property real barFontSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)

  readonly property real contentWidth: root.isVertical ? root.capsuleHeight : icon.implicitWidth + root.theme.marginM * 2
  readonly property real contentHeight: root.capsuleHeight

  readonly property color contentColor: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurfaceVariant

  readonly property string tooltipText: pluginApi?.tr("bar_widget.tooltip") || "Show Wi-Fi QR code"

  implicitWidth: contentWidth
  implicitHeight: contentHeight

  // Visual capsule - pixel-perfect centered
  Rectangle {
    id: visualCapsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    radius: root.theme.radiusL
    color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    AtmoIcon {
      id: icon
      anchors.centerIn: parent
      icon: "qrcode"
      color: root.contentColor
      applyUiScale: false
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor

    onClicked: function (mouse) {
      if (mouse.button === Qt.LeftButton) {
        if (pluginApi) {
          Logger.i("WifiQR", "Opening Wi-Fi QR panel");
          pluginApi.openPanel(root.screen, root);
        }
      } else if (mouse.button === Qt.RightButton) {
        root.openWidgetMenu();
      }
    }
    onEntered: {
      root.pluginApi?.showTooltip?.(root, tooltipText);
    }
    onExited: {
      root.pluginApi?.hideTooltip?.(root);
    }
  }

  // Right-click context menu
  function openWidgetMenu() {
    root.pluginApi?.showContextMenu(root, () => [
      { id: "open-panel", label: root.pluginApi.tr("bar_widget.open_panel") || "Open Panel", icon: "qrcode" }
    ], action => {
      if (action === "open-panel")
        root.pluginApi.openPanel(root.screen, root);
    }, { kind: "content" });
  }
}
