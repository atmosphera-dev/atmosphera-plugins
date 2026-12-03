import QtQuick
import Quickshell

import qs.Commons
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
  id: root
  tooltipApi: root.pluginApi

  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)

  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  readonly property var mainInstance: pluginApi?.mainInstance
  readonly property var cfg: pluginApi?.pluginSettings || ({})
  readonly property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
  readonly property string iconColorKey: cfg.iconColor ?? defaults.iconColor ?? "none"
  readonly property color resolvedIconColor: AtmoColor.resolveColorKey(iconColorKey)
  readonly property bool hasCustomIconColor: iconColorKey !== "none"

  icon: "wallpaper-selector"
  tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
  baseSize: root.layout?.capsuleHeight ?? Style.getCapsuleHeightForScreen(screen?.name)
  applyUiScale: false
  customRadius: Style.radiusL
  colorBg: Style.capsuleColor
  colorFg: {
    if (root.hasCustomIconColor) {
      return root.resolvedIconColor;
    }
    return AtmoColor.mOnSurface;
  }

  border.color: Style.capsuleBorderColor
  border.width: Style.capsuleBorderWidth

  tooltipText: {
    if (mainInstance?.checkingEngine) {
      return pluginApi?.tr("widget.tooltip.checking");
    }
    if (!mainInstance?.engineAvailable) {
      return pluginApi?.tr("widget.tooltip.unavailable");
    }
    if (mainInstance?.isApplying) {
      return pluginApi?.tr("widget.tooltip.running");
    }
    return pluginApi?.tr("widget.tooltip.ready");
  }

  onClicked: {
    if (pluginApi) {
      pluginApi.togglePanel(root.screen, this);
    }
  }

  function openWidgetMenu() {
    pluginApi?.showContextMenu(root, () => [
      {
        "label": pluginApi?.tr("menu.refreshWallpapers"),
        "id": "refreshWallpapers",
        "icon": "refresh"
      },
      {
        "label": mainInstance?.engineRunning ? pluginApi?.tr("menu.stop") : pluginApi?.tr("menu.start"),
        "id": mainInstance?.engineRunning ? "stop" : "start",
        "icon": mainInstance?.engineRunning ? "player-stop" : "player-play"
      }
    ], action => {
      if (action === "refreshWallpapers") {
        mainInstance?.refreshWallpaperCache(true, true, pluginApi?.settingsContext);
      } else if (action === "stop") {
        mainInstance?.stopAll(true);
      } else if (action === "start") {
        mainInstance?.reload(true, pluginApi?.settingsContext);
      }
    });
  }

  onRightClicked: {
    root.openWidgetMenu();
  }
}
