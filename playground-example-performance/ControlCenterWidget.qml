// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/ControlCenter/Widgets/AtmospheraPerformance.qml.
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Power
import qs.Widgets

AtmoIconButtonHot {
  required property var pluginApi
  tooltipApi: pluginApi
  property ShellScreen screen

  icon: PowerProfileService.atmospheraPerformanceMode ? "rocket" : "rocket-off"
  tooltipText: I18n.tr("tooltips.atmosphera-performance-enabled")
  hot: PowerProfileService.atmospheraPerformanceMode
  onClicked: PowerProfileService.toggleAtmospheraPerformance()
}
