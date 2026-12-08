// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/ControlCenter/Widgets/Bluetooth.qml.
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Networking
import qs.Services.UI
import qs.Widgets

AtmoIconButtonHot {
  id: root
  required property var pluginApi
  tooltipApi: pluginApi
  property ShellScreen screen

  icon: !BluetoothService.enabled ? "bluetooth-off" : ((BluetoothService.connectedDevices && BluetoothService.connectedDevices.length > 0) ? "bluetooth-connected" : "bluetooth")
  tooltipText: I18n.tr("common.bluetooth")
  onClicked: {
    root.pluginApi.togglePanel(root.screen, this);
  }
  onRightClicked: {
    if (!NetworkService.airplaneModeEnabled) {
      BluetoothService.setBluetoothEnabled(!BluetoothService.enabled);
    }
  }
}
