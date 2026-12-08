// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/ControlCenter/Widgets/KeepAwake.qml.
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Power
import qs.Widgets

AtmoIconButtonHot {
  id: root
  required property var pluginApi
  tooltipApi: pluginApi
  property ShellScreen screen

  icon: IdleInhibitorService.isInhibited ? "keep-awake-on" : "keep-awake-off"
  hot: IdleInhibitorService.isInhibited
  tooltipText: I18n.tr("tooltips.keep-awake")
  onClicked: IdleInhibitorService.manualToggle()
}
