// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/ControlCenter/Widgets/Notifications.qml.
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.System
import qs.Services.UI
import qs.Widgets

AtmoIconButtonHot {
  id: root
  required property var pluginApi
  tooltipApi: pluginApi
  property ShellScreen screen

  icon: NotificationService.doNotDisturb ? "bell-off" : "bell"
  hot: NotificationService.doNotDisturb
  tooltipText: I18n.tr("common.notifications")
  onClicked: root.pluginApi.togglePanel(root.screen, root)
  onRightClicked: NotificationService.doNotDisturb = !NotificationService.doNotDisturb
}
