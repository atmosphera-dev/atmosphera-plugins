// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Bar/Widgets/ActiveWindow.qml.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Wayland
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

Item {
  id: root
  required property var pluginApi
  readonly property var theme: pluginApi.theme
  readonly property var layout: pluginApi.layoutFor(root)
  readonly property var settings: pluginApi.pluginSettings ?? pluginApi.manifest.metadata.defaultSettings
  readonly property bool vertical: layout?.barIsVertical ?? false
  readonly property real barHeight: layout?.barHeight ?? 0
  readonly property real capsuleHeight: layout?.capsuleHeight ?? 0
  readonly property bool hasFocusedWindow: CompositorService.getFocusedWindow() !== null
  readonly property string windowTitle: CompositorService.getFocusedWindowTitle() || "No active window"
  readonly property bool collapsed: !hasFocusedWindow && settings.hideMode === "hidden"
  readonly property int iconSize: theme.toOdd(capsuleHeight * 0.75)
  readonly property int verticalSize: theme.toOdd(capsuleHeight * 0.85)
  readonly property real contentWidth: Math.ceil(theme.margin2S
    + (settings.showIcon ? iconSize + (settings.showText ? theme.marginS : 0) : 0)
    + (settings.showText ? title.measuredWidth + theme.margin2XXS : 0))
  readonly property real dynamicWidth: settings.useFixedWidth ? settings.maxWidth : Math.min(contentWidth, settings.maxWidth)
  property string appIconName: appIconForFocus()

  Layout.preferredHeight: vertical ? -1 : barHeight
  Layout.preferredWidth: vertical ? barHeight : -1
  implicitWidth: collapsed ? 0 : (vertical ? verticalSize : dynamicWidth)
  implicitHeight: vertical ? (collapsed ? 0 : verticalSize) : barHeight
  visible: !collapsed || opacity > 0
  opacity: collapsed || (!hasFocusedWindow && settings.hideMode === "transparent") ? 0 : 1
  Behavior on opacity { NumberAnimation { duration: root.theme.animationNormal; easing.type: Easing.OutCubic } }
  Behavior on implicitWidth { NumberAnimation { duration: root.theme.animationNormal; easing.type: Easing.InOutCubic } }
  Behavior on implicitHeight { NumberAnimation { duration: root.theme.animationNormal; easing.type: Easing.InOutCubic } }

  function appIconForFocus(): string {
    const appId = CompositorService.getFocusedWindow()?.appId;
    if (appId) {
      const name = ThemeIcons.iconNameForAppId(String(appId).toLowerCase());
      if (name)
        return name;
    }
    const fallbackId = CompositorService.isHyprland ? ToplevelManager.activeToplevel?.appId : "";
    return (fallbackId && ThemeIcons.iconNameForAppId(String(fallbackId).toLowerCase())) || "user-desktop";
  }

  Connections {
    target: CompositorService
    function onActiveWindowChanged() { root.appIconName = root.appIconForFocus(); }
    function onWindowListChanged() { root.appIconName = root.appIconForFocus(); }
  }

  component WindowIcon: AtmoAppIcon {
    name: root.appIconName
    smooth: true
    layer.enabled: root.settings.colorizeIcons
    layer.effect: ShaderEffect {
      property color targetColor: root.vertical || Settings.data.colorSchemes.darkMode ? root.theme.mOnSurface : root.theme.mSurfaceVariant
      property real colorizeMode: 0.0
      fragmentShader: Qt.resolvedUrl("Shaders/appicon_colorize.frag.qsb")
    }
  }

  Rectangle {
    id: capsule
    anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
    anchors.verticalCenter: root.vertical ? undefined : parent.verticalCenter
    width: root.collapsed ? 0 : (root.vertical ? root.verticalSize : root.dynamicWidth)
    height: root.vertical ? width : root.capsuleHeight
    radius: root.theme.radiusM
    color: root.theme.capsuleColor
    border.color: root.theme.capsuleBorderColor
    border.width: root.layout?.capsuleBorderWidth ?? 0
    Behavior on width { NumberAnimation { duration: root.theme.animationNormal; easing.type: Easing.InOutCubic } }

    RowLayout {
      anchors.left: parent.left
      anchors.leftMargin: root.theme.marginS
      anchors.verticalCenter: parent.verticalCenter
      spacing: root.theme.marginS
      visible: !root.vertical

      WindowIcon {
        visible: root.settings.showIcon
        Layout.preferredWidth: root.iconSize
        Layout.preferredHeight: root.iconSize
      }

      NScrollText {
        id: title
        visible: root.settings.showText
        Layout.preferredHeight: root.capsuleHeight
        text: root.windowTitle
        fadeRoundLeftCorners: !root.settings.showIcon
        maxWidth: Math.max(20, capsule.width - root.theme.margin2S - root.theme.margin2XXS
          - (root.settings.showIcon ? root.iconSize + root.theme.marginS : 0))
        scrollMode: root.settings.scrollingMode === "always" ? NScrollText.ScrollMode.Always
          : (root.settings.scrollingMode === "hover" ? NScrollText.ScrollMode.Hover : NScrollText.ScrollMode.Never)
        forcedHover: pointer.containsMouse
        fadeExtent: 0.1
        fadeCornerRadius: root.theme.radiusM

        NText {
          text: root.windowTitle
          pointSize: root.layout?.barFontSize ?? 0
          applyUiScale: false
          font.weight: root.theme.fontWeightMedium
          color: root.theme.resolveColorKey(root.settings.textColor)
        }
      }
    }

    WindowIcon {
      anchors.centerIn: parent
      width: root.iconSize
      height: width
      visible: root.vertical
    }
  }

  MouseArea {
    id: pointer
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.NoButton
    onEntered: {
      if (root.vertical || root.settings.scrollingMode === "never")
        root.pluginApi.showTooltip(root, root.windowTitle);
    }
    onExited: root.pluginApi.hideTooltip(root)
  }
}
