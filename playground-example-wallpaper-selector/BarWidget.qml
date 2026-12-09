// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
  id: root

  property ShellScreen screen
  required property var pluginApi
  tooltipApi: root.pluginApi

  readonly property var layout: pluginApi?.layoutFor(root)

  readonly property var widgetMetadata: pluginApi?.manifest?.metadata?.defaultSettings ?? ({})
  readonly property var widgetSettings: pluginApi?.pluginSettings ?? ({})
  readonly property string screenName: screen?.name ?? ""

  readonly property string iconColorKey: widgetSettings.iconColor !== undefined ? widgetSettings.iconColor : widgetMetadata.iconColor

  enabled: Settings.data.wallpaper.enabled
  baseSize: layout?.capsuleHeight ?? 0
  applyUiScale: false
  customRadius: root.pluginApi.theme.radiusL
  icon: Icon.wallpaperSelector
  tooltipText: {
    if (root.pluginApi.panelOpenScreen === screen) {
      return "";
    } else {
      return I18n.tr("tooltips.wallpaper-selector");
    }
  }
  tooltipDirection: layout?.tooltipDirection ?? "bottom"
  colorBg: root.pluginApi.theme.capsuleColor
  colorFg: root.pluginApi.theme.resolveColorKey(iconColorKey)
  border.color: root.pluginApi.theme.capsuleBorderColor
  border.width: root.layout?.capsuleBorderWidth ?? 0

  function openWidgetMenu(item) {
    root.pluginApi?.showContextMenu(item, () => [
    {
      "label": I18n.tr("actions.random-wallpaper"),
      "id": "random-wallpaper",
      "icon": "dice"
    },
    ], action => {
      if (action === "random-wallpaper") {
        WallpaperService.setRandomWallpaper();
      }
    });
  }

  onClicked: root.pluginApi.togglePanel(screen, Settings.data.wallpaper.panelPosition === "follow_bar" ? root : undefined)
  onRightClicked: {
    root.openWidgetMenu(root);
  }
}
