// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls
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

  readonly property var widgetMetadata: pluginApi?.manifest?.metadata?.defaultSettings ?? ({})
  readonly property var widgetSettings: pluginApi?.pluginSettings ?? ({})
  readonly property string screenName: screen?.name ?? ""

  readonly property string valueIconColor: widgetSettings.iconColor !== undefined ? widgetSettings.iconColor : widgetMetadata.iconColor

  readonly property color iconColor: root.pluginApi.theme.resolveColorKey(valueIconColor)

  icon: Icon.settings
  tooltipText: SettingsPanelService.isWindowOpen ? "" : I18n.tr("tooltips.open-settings")
  tooltipDirection: layout?.tooltipDirection ?? "bottom"
  baseSize: layout?.capsuleHeight ?? 0
  applyUiScale: false
  customRadius: root.pluginApi.theme.radiusL
  colorBg: root.pluginApi.theme.capsuleColor
  colorFg: iconColor
  colorBgHover: root.pluginApi.theme.mHover
  colorFgHover: root.pluginApi.theme.mOnHover
  colorBorder: root.pluginApi.theme.capsuleBorderColor
  colorBorderHover: root.pluginApi.theme.capsuleBorderColor

  onClicked: SettingsPanelService.toggle(undefined, undefined, screen)
  onRightClicked: {
    root.pluginApi?.showContextMenu(root, []);
  }
}
