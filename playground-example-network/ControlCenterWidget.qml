// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/ControlCenter/Widgets/Network.qml.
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
  icon: NetworkService.getIcon()
  tooltipText: NetworkService.getStatusText(true)
  onClicked: {
    root.pluginApi.togglePanel(root.screen, this);
  }
  onRightClicked: {
    if (!NetworkService.airplaneModeEnabled) {
      NetworkService.setWifiEnabled(!NetworkService.wifiEnabled);
    }
  }
}
