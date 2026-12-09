// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Bar/Widgets/PowerProfile.qml.
import QtQuick
import QtQuick.Layouts
import Quickshell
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
  visible: PowerProfileService.available
  icon: PowerProfileService.getIcon()
  tooltipText: I18n.tr("tooltips.power-profile", {
                         "profile": PowerProfileService.getName()
                       })
  tooltipDirection: layout?.tooltipDirection ?? "bottom"
  colorBg: PowerProfileService.isDefault() ? root.pluginApi.theme.capsuleColor : root.pluginApi.theme.mPrimary
  colorFg: PowerProfileService.isDefault() ? root.pluginApi.theme.resolveColorKey(iconColorKey) : root.pluginApi.theme.mOnPrimary
  border.color: root.pluginApi.theme.capsuleBorderColor
  border.width: root.layout?.capsuleBorderWidth ?? 0
  onClicked: PowerProfileService.cycleProfile()

  onRightClicked: {
    root.pluginApi?.showContextMenu(root, []);
  }
}
