// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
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

  readonly property string iconColorKey: (widgetSettings.iconColor !== undefined) ? widgetSettings.iconColor : widgetMetadata.iconColor

  baseSize: layout?.capsuleHeight ?? 0
  applyUiScale: false
  customRadius: root.pluginApi.theme.radiusL
  icon: Icon.sessionControl
  tooltipText: {
    if (root.pluginApi.panelOpenScreen === screen)
      return "";
    else
      return I18n.tr("tooltips.session-menu");
  }
  tooltipDirection: layout?.tooltipDirection ?? "bottom"
  colorBg: root.pluginApi.theme.capsuleColor
  colorFg: root.pluginApi.theme.resolveColorKey(iconColorKey)
  border.color: root.pluginApi.theme.capsuleBorderColor
  border.width: root.layout?.capsuleBorderWidth ?? 0

  onClicked: root.pluginApi.togglePanel(screen)
  onRightClicked: {
    root.pluginApi?.showContextMenu(root, []);
  }
}
