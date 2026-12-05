import QtQuick
import Quickshell
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  tooltipApi: root.pluginApi

  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
  applyUiScale: false
  icon: "keyboard"
  tooltipText: pluginApi?.tr("barwidget.tooltip")
  tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
  customRadius: root.theme.radiusL

  colorBg: root.theme.capsuleColor
  colorFg: root.theme.mOnSurface
  colorBgHover: root.theme.mHover
  colorFgHover: root.theme.mOnHover
  colorBorder: "transparent"
  colorBorderHover: "transparent"

  border.color: root.theme.capsuleBorderColor
  border.width: root.theme.capsuleBorderWidth

  function openWidgetMenu() {
    root.pluginApi?.showContextMenu(root, () => [
      {
        "label": root.pluginApi?.tr("barwidget.open"),
        "id": "open-panel",
        "icon": "keyboard"
      }
    ], action => {
      if (action === "open-panel") {
        root.pluginApi?.openPanel(root.screen);
      }
    });
  }

  onClicked: {
    if (pluginApi) {
      pluginApi.openPanel(screen);
    }
  }

  onRightClicked: {
    root.openWidgetMenu();
  }
}
