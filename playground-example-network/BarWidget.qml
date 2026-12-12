// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Bar/Widgets/Network.qml.
import QtQuick
import QtQuick.Controls
import Quickshell
import qs.Commons
import qs.Services.Networking
import qs.Services.UI
import qs.Widgets

Item {
  id: root

  property ShellScreen screen
  required property var pluginApi

  readonly property var layout: pluginApi?.layoutFor(root)

  readonly property var widgetMetadata: pluginApi.manifest.metadata.defaultSettings
  readonly property var widgetSettings: pluginApi.pluginSettings ?? ({})

  readonly property string barPosition: layout?.barPosition ?? "none"
  readonly property bool isBarVertical: layout?.barIsVertical ?? false
  readonly property string displayMode: widgetSettings.displayMode !== undefined ? widgetSettings.displayMode : widgetMetadata.displayMode
  readonly property string iconColorKey: widgetSettings.iconColor !== undefined ? widgetSettings.iconColor : widgetMetadata.iconColor
  readonly property string textColorKey: widgetSettings.textColor !== undefined ? widgetSettings.textColor : widgetMetadata.textColor

  implicitWidth: pill.width
  implicitHeight: pill.height

  function openWidgetMenu(item) {
    root.pluginApi?.showContextMenu(item, () => [
    {
      "label": NetworkService.wifiEnabled ? I18n.tr("actions.disable-wifi") : I18n.tr("actions.enable-wifi"),
      "id": "toggle-wifi",
      "icon": NetworkService.wifiEnabled ? "wifi-off" : "wifi",
      "enabled": !NetworkService.airplaneModeEnabled && NetworkService.wifiAvailable
    },
    {
      "label": I18n.tr("common.wifi") + " " + I18n.tr("tooltips.open-settings"),
      "id": "wifi-settings",
      "action": "wifi-settings"
    },
    ], action => {
      if (action === "toggle-wifi") {
        NetworkService.setWifiEnabled(!NetworkService.wifiEnabled);
      } else if (action === "wifi-settings") {
        SettingsPanelService.openToTab(15, 0, screen);
      }
    });
  }

  BarPill {
    id: pill
    tooltipApi: root.pluginApi
    barLayout: root.layout
    screen: root.screen
    oppositeDirection: root.layout?.pillOppositeDirection ?? false
    customIconColor: root.pluginApi.theme.resolveColorKeyOptional(root.iconColorKey)
    customTextColor: root.pluginApi.theme.resolveColorKeyOptional(root.textColorKey)
    icon: NetworkService.getIcon()
    text: NetworkService.getStatusText(false)
    autoHide: false
    forceOpen: !isBarVertical && root.displayMode === "alwaysShow"
    forceClose: isBarVertical || root.displayMode === "alwaysHide" || text === ""
    onClicked: {
      root.pluginApi.togglePanel(root.screen, this);
    }
    onRightClicked: {
      root.openWidgetMenu(pill);
    }
    tooltipText: {
      if (root.pluginApi.panelOpenScreen !== null && root.pluginApi.panelOpenScreen === root.screen) {
        return "";
      }
      return NetworkService.getStatusText(true);
    }
  }
}
