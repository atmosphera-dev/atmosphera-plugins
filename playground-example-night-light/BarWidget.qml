// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Bar/Widgets/NightLight.qml.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Services.System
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
  colorBg: Settings.data.nightLight.enabled ? root.pluginApi.theme.mPrimary : root.pluginApi.theme.capsuleColor
  colorFg: Settings.data.nightLight.enabled ? root.pluginApi.theme.mOnPrimary : root.pluginApi.theme.resolveColorKey(iconColorKey)
  border.color: root.pluginApi.theme.capsuleBorderColor
  border.width: root.layout?.capsuleBorderWidth ?? 0

  icon: Settings.data.nightLight.enabled ? (Settings.data.nightLight.forced ? "nightlight-forced" : "nightlight-on") : "nightlight-off"
  tooltipText: Settings.data.nightLight.enabled ? (Settings.data.nightLight.forced ? I18n.tr("common.night-light") : I18n.tr("common.night-light")) : I18n.tr("common.night-light")
  tooltipDirection: layout?.tooltipDirection ?? "bottom"
  onClicked: {
    // Check if wlsunset is available before enabling night light
    if (!ProgramCheckerService.wlsunsetAvailable) {
      root.pluginApi?.showToast(root, {
                                  kind: "warning",
                                  title: I18n.tr("common.night-light"),
                                  description: I18n.tr("toast.night-light.not-installed")
                                });
      return;
    }

    if (!Settings.data.nightLight.enabled) {
      Settings.data.nightLight.enabled = true;
      Settings.data.nightLight.forced = false;
    } else if (Settings.data.nightLight.enabled && !Settings.data.nightLight.forced) {
      Settings.data.nightLight.forced = true;
    } else {
      Settings.data.nightLight.enabled = false;
      Settings.data.nightLight.forced = false;
    }
  }

  onRightClicked: {
    root.pluginApi?.showContextMenu(root, []);
  }
}
