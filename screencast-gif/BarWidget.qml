import QtQuick
import Quickshell
import qs.Commons
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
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

  baseSize: root.layout?.capsuleHeight ?? Style.getCapsuleHeightForScreen(screenName)
  applyUiScale: false
  customRadius: Style.radiusL
  icon: "circle-filled"
  tooltipText: recording ? pluginApi?.tr("widget.tooltip.recording") : pluginApi?.tr("widget.tooltip.idle")
  tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screenName)
  colorBg: recording ? AtmoColor.mError : Style.capsuleColor
  colorFg: recording ? AtmoColor.mOnError : AtmoColor.mOnSurface
  colorBgHover: recording ? AtmoColor.mError : AtmoColor.mHover
  colorFgHover: recording ? AtmoColor.mOnError : AtmoColor.mOnHover
  colorBorder: Style.capsuleBorderColor
  colorBorderHover: Style.capsuleBorderColor

  onClicked: pluginApi?.mainInstance?.trigger(pluginApi.settingsContext)
}
