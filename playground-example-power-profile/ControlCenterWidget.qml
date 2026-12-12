// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/ControlCenter/Widgets/PowerProfile.qml.
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Power
import qs.Widgets

// Performance
AtmoIconButtonHot {
  required property var pluginApi
  tooltipApi: pluginApi
  property ShellScreen screen

  readonly property bool hasPP: PowerProfileService.available

  enabled: hasPP
  icon: PowerProfileService.getIcon()
  hot: !PowerProfileService.isDefault()
  tooltipText: I18n.tr("control-center.power-profile.tooltip-action")
  onClicked: PowerProfileService.cycleProfile()
}
