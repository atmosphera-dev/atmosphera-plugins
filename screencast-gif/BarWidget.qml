import QtQuick
import Quickshell
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  tooltipApi: root.pluginApi

  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0
  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)

  readonly property bool recording: pluginApi?.mainInstance?.recordingActive ?? false
  readonly property string screenName: screen?.name ?? ""

  baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
  applyUiScale: false
  customRadius: root.theme.radiusL
  icon: "circle-filled"
  tooltipText: recording ? pluginApi?.tr("widget.tooltip.recording") : pluginApi?.tr("widget.tooltip.idle")
  tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screenName)
  colorBg: recording ? root.theme.mError : root.theme.capsuleColor
  colorFg: recording ? root.theme.mOnError : root.theme.mOnSurface
  colorBgHover: recording ? root.theme.mError : root.theme.mHover
  colorFgHover: recording ? root.theme.mOnError : root.theme.mOnHover
  colorBorder: root.theme.capsuleBorderColor
  colorBorderHover: root.theme.capsuleBorderColor

  onClicked: pluginApi?.mainInstance?.trigger(pluginApi.settingsContext)
}
