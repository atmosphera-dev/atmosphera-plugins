// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Bar/Widgets/AtmospheraPerformance.qml.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Services.Power
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
  id: root

  property ShellScreen screen
  required property var pluginApi
  tooltipApi: root.pluginApi

  readonly property var layout: pluginApi?.layoutFor(root)

  readonly property var widgetMetadata: pluginApi.manifest.metadata.defaultSettings
  readonly property var widgetSettings: pluginApi.pluginSettings ?? ({})

  readonly property string iconColorKey: widgetSettings.iconColor !== undefined ? widgetSettings.iconColor : widgetMetadata.iconColor

  baseSize: layout?.capsuleHeight ?? 0
  applyUiScale: false
  customRadius: root.pluginApi.theme.radiusL
  colorBg: PowerProfileService.atmospheraPerformanceMode ? root.pluginApi.theme.mPrimary : root.pluginApi.theme.capsuleColor
  colorFg: PowerProfileService.atmospheraPerformanceMode ? root.pluginApi.theme.mOnPrimary : root.pluginApi.theme.resolveColorKey(iconColorKey)
  border.color: root.pluginApi.theme.capsuleBorderColor
  border.width: root.layout?.capsuleBorderWidth ?? 0

  icon: PowerProfileService.atmospheraPerformanceMode ? "rocket" : "rocket-off"
  tooltipText: PowerProfileService.atmospheraPerformanceMode ? I18n.tr("tooltips.atmosphera-performance-enabled") : I18n.tr("tooltips.atmosphera-performance-enabled")
  tooltipDirection: layout?.tooltipDirection ?? "bottom"
  onClicked: PowerProfileService.toggleAtmospheraPerformance()

  onRightClicked: {
    root.pluginApi?.showContextMenu(root, []);
  }
}
