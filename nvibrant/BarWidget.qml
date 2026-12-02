import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.UI
import qs.Widgets

Item {
  id: root

  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  readonly property var cfg: pluginApi?.pluginSettings ?? ({})
  readonly property var defaults: pluginApi?.manifest?.metadata?.defaultSettings ?? ({})

  readonly property bool vibrantEnabled: cfg.enabled ?? defaults.enabled ?? false
  readonly property int vibranceValue: cfg.vibranceValue ?? defaults.vibranceValue ?? 512
  readonly property int displayIndex: (cfg.displayIndex ?? defaults.displayIndex ?? 1) - 1

  readonly property real contentWidth: root.layout?.capsuleHeight ?? Style.capsuleHeight
  readonly property real contentHeight: root.layout?.capsuleHeight ?? Style.capsuleHeight

  implicitWidth: contentWidth
  implicitHeight: contentHeight

  function toggle() {
    return pluginApi?.mainInstance?.toggle(pluginApi) ?? false;
  }

  Rectangle {
    id: visualCapsule
    x: Style.pixelAlignCenter(parent.width, width)
    y: Style.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    radius: Style.radiusL
    color: mouseArea.containsMouse ? AtmoColor.mHover : Style.capsuleColor
    border.color: Style.capsuleBorderColor
    border.width: Style.capsuleBorderWidth

    AtmoIcon {
      anchors.centerIn: parent
      icon: "contrast"
      applyUiScale: false
      color: root.vibrantEnabled ? AtmoColor.mPrimary : (mouseArea.containsMouse ? AtmoColor.mOnHover : AtmoColor.mOnSurface)
    }
  }

  NPopupContextMenu {
    id: contextMenu
    model: [
      {
        "label": root.vibrantEnabled ? pluginApi?.tr("panel.disable-vibrance") : pluginApi?.tr("panel.enable-vibrance"),
        "action": "toggle",
        "icon": root.vibrantEnabled ? "eye-off" : "eye"
      },
      {
        "label": pluginApi?.tr("panel.settings"),
        "action": "widget-settings",
        "icon": "settings"
      }
    ]
    onTriggered: action => {
      contextMenu.close();
      PanelService.closeContextMenu(screen);
      if (action === "toggle") {
        root.toggle();
      } else if (action === "widget-settings") {
        BarService.openPluginSettings(screen, pluginApi.manifest);
      }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    onClicked: mouse => {
      if (mouse.button === Qt.LeftButton) {
        root.toggle();
      } else if (mouse.button === Qt.RightButton) {
        PanelService.showContextMenu(contextMenu, root, screen);
      }
    }
  }
}
