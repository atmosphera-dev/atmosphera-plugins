// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Bar/Widgets/DarkMode.qml.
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

  readonly property var widgetMetadata: pluginApi.manifest.metadata.defaultSettings
  readonly property var widgetSettings: pluginApi.pluginSettings ?? ({})

  readonly property string iconColorKey: widgetSettings.iconColor !== undefined ? widgetSettings.iconColor : widgetMetadata.iconColor

  icon: Icon.darkMode
  tooltipText: Settings.data.colorSchemes.darkMode ? I18n.tr("tooltips.switch-to-light-mode") : I18n.tr("tooltips.switch-to-dark-mode")
  tooltipDirection: layout?.tooltipDirection ?? "bottom"
  baseSize: layout?.capsuleHeight ?? 0
  applyUiScale: false
  customRadius: root.pluginApi.theme.radiusL
  colorBg: root.pluginApi.theme.capsuleColor
  colorFg: root.pluginApi.theme.resolveColorKey(iconColorKey)
  onClicked: Settings.data.colorSchemes.darkMode = !Settings.data.colorSchemes.darkMode

  border.color: root.pluginApi.theme.capsuleBorderColor
  border.width: root.layout?.capsuleBorderWidth ?? 0

  onRightClicked: {
    root.pluginApi?.showContextMenu(root, []);
  }
}
