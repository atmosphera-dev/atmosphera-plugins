// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Bar/Widgets/Bluetooth.qml.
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
      "label": BluetoothService.enabled ? I18n.tr("actions.disable-bluetooth") : I18n.tr("actions.enable-bluetooth"),
      "id": "toggle-bluetooth",
      "icon": BluetoothService.enabled ? "bluetooth-off" : "bluetooth",
      "enabled": !NetworkService.airplaneModeEnabled && BluetoothService.bluetoothAvailable
    },
    {
      "label": I18n.tr("common.bluetooth") + " " + I18n.tr("tooltips.open-settings"),
      "id": "bluetooth-settings",
      "action": "bluetooth-settings"
    },
    ], action => {
      if (action === "toggle-bluetooth") {
        BluetoothService.setBluetoothEnabled(!BluetoothService.enabled);
      } else if (action === "bluetooth-settings") {
        SettingsPanelService.openToTab(15, 1, screen);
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
    icon: !BluetoothService.enabled ? "bluetooth-off" : ((BluetoothService.connectedDevices && BluetoothService.connectedDevices.length > 0) ? "bluetooth-connected" : "bluetooth")
    text: {
      if (BluetoothService.connectedDevices && BluetoothService.connectedDevices.length > 0) {
        const firstDevice = BluetoothService.connectedDevices[0];
        return firstDevice.name || firstDevice.deviceName;
      }
      return "";
    }
    suffix: {
      if (BluetoothService.connectedDevices && BluetoothService.connectedDevices.length > 1) {
        return ` + ${BluetoothService.connectedDevices.length - 1}`;
      }
      return "";
    }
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
      if (pill.text !== "") {
        return pill.text;
      }
      return I18n.tr("tooltips.bluetooth-devices");
    }
  }
}
