import Quickshell
import qs.Widgets

AtmoIconButton {
  id: root

  required property var pluginApi
  property ShellScreen screen
  readonly property var layout: pluginApi.layoutFor(root)
  readonly property var theme: pluginApi.theme

  icon: "terminal"
  tooltipApi: root.pluginApi
  tooltipText: root.pluginApi.manifest.name
  tooltipDirection: root.layout?.tooltipDirection ?? "bottom"
  baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(root.screen?.name)
  applyUiScale: false
  customRadius: root.theme.radiusL

  colorBg: root.theme.capsuleColor
  colorFg: root.theme.mOnSurface
  colorBgHover: root.theme.mHover
  colorFgHover: root.theme.mOnHover
  colorBorder: "transparent"
  colorBorderHover: "transparent"
  border.color: root.theme.capsuleBorderColor
  border.width: root.theme.capsuleBorderWidth

  onClicked: root.pluginApi.mainInstance?.toggleEditor()
}
