import QtQuick
import Quickshell
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  tooltipApi: root.pluginApi

  // Required properties for bar widgets
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  // Plugin API (injected by PluginService)
  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  // Bound to plugin-managed state so color changes are event-driven (no polling loop).
  readonly property bool recording: pluginApi?.mainInstance?.recordingActive ?? false

  // Per-screen bar properties
  readonly property string screenName: screen?.name ?? ""
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)

  // AtmoIconButton configuration
  baseSize: capsuleHeight
  applyUiScale: false
  customRadius: root.theme.radiusL
  icon: "screenshot"
  tooltipText: pluginApi?.tr("panel.title")
  tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screenName)
  colorBg: recording ? root.theme.mError : root.theme.capsuleColor
  colorFg: recording ? root.theme.mOnError : root.theme.mOnSurface
  colorBgHover: recording ? root.theme.mError : root.theme.mHover
  colorFgHover: recording ? root.theme.mOnError : root.theme.mOnHover
  colorBorder: root.theme.capsuleBorderColor
  colorBorderHover: root.theme.capsuleBorderColor

  onClicked: {
    if (pluginApi) {
      pluginApi.openPanel(root.screen, root)
    }
  }

  onRightClicked: pluginApi?.showContextMenu(root, [])

}