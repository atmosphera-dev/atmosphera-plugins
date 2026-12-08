// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import qs.Commons
import qs.Services.System
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
  id: root

  property ShellScreen screen
  required property var pluginApi
  tooltipApi: root.pluginApi

  // Standalone uses have no bar host.
  readonly property var layout: pluginApi?.layoutFor(root)

  readonly property var widgetMetadata: pluginApi?.manifest?.metadata?.defaultSettings ?? ({})
  readonly property var widgetSettings: pluginApi?.pluginSettings ?? ({})
  readonly property string screenName: screen?.name ?? ""

  readonly property string customIcon: widgetSettings.icon !== undefined ? widgetSettings.icon : widgetMetadata.icon
  readonly property bool useDistroLogo: widgetSettings.useDistroLogo !== undefined ? widgetSettings.useDistroLogo : widgetMetadata.useDistroLogo
  readonly property string customIconPath: widgetSettings.customIconPath !== undefined ? widgetSettings.customIconPath : widgetMetadata.customIconPath
  readonly property bool enableColorization: widgetSettings.enableColorization !== undefined ? widgetSettings.enableColorization : widgetMetadata.enableColorization
  readonly property string colorizeSystemIcon: widgetSettings.colorizeSystemIcon !== undefined ? widgetSettings.colorizeSystemIcon : widgetMetadata.colorizeSystemIcon

  readonly property color iconColor: {
    if (!enableColorization)
      return root.pluginApi.theme.mOnSurface;
    return root.pluginApi.theme.resolveColorKey(colorizeSystemIcon);
  }

  // If we have a custom path and not using distro logo, use the theme icon.
  // If using distro logo, don't use theme icon.
  icon: (customIconPath === "" && !useDistroLogo) ? customIcon : ""
  tooltipText: {
    if (!screen || root.pluginApi.panelOpenScreen === screen) {
      return "";
    } else {
      return I18n.tr("tooltips.open-control-center");
    }
  }
  tooltipDirection: layout?.tooltipDirection ?? "bottom"
  baseSize: layout?.capsuleHeight ?? root.pluginApi.theme.getCapsuleHeightForScreen(screen?.name)
  applyUiScale: false
  customRadius: root.pluginApi.theme.radiusL
  colorBg: root.pluginApi.theme.capsuleColor
  colorFg: iconColor
  colorBgHover: root.pluginApi.theme.mHover
  colorFgHover: root.pluginApi.theme.mOnHover
  colorBorder: root.pluginApi.theme.capsuleBorderColor
  colorBorderHover: root.pluginApi.theme.capsuleBorderColor

  function openWidgetMenu(item) {
    root.pluginApi?.showContextMenu(item, () => [
    {
      "label": I18n.tr("actions.open-launcher"),
      "id": "open-launcher",
      "action": "open-launcher"
    },
    ], action => {
      if (action === "open-launcher") {
        root.pluginApi.requestLauncher(root, { action: "toggle" });
      }
    });
  }

  onClicked: root.pluginApi.togglePanel(screen, Settings.data.controlCenter.position === "close_to_bar_button" ? root : undefined)
  onRightClicked: {
    root.openWidgetMenu(root);
  }
  onMiddleClicked: root.pluginApi.requestLauncher(root, { action: "toggle" })

  NImageIcon {
    id: customOrDistroLogo
    anchors.centerIn: parent
    width: root.buttonSize * 0.8
    height: width
    source: {
      if (useDistroLogo)
        return HostService.osLogo;
      if (customIconPath !== "")
        return customIconPath.startsWith("file://") ? customIconPath : "file://" + customIconPath;
      return "";
    }
    visible: source !== ""
    smooth: true
    layer.enabled: (enableColorization) && (useDistroLogo || customIconPath !== "")
    layer.effect: ShaderEffect {
      property color targetColor: !root.hovering ? root.iconColor : root.pluginApi.theme.mOnHover
      property real colorizeMode: 2.0

      fragmentShader: Qt.resolvedUrl("appicon_colorize.frag.qsb")
    }
  }
}
