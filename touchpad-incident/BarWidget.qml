import QtQuick
import Quickshell
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  tooltipApi: root.pluginApi

  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  readonly property var marker: pluginApi?.mainInstance
  readonly property string resultState: marker ? marker.resultState : "idle"

  baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen ? screen.name : "")
  applyUiScale: false
  customRadius: root.theme.radiusL
  colorBg: root.theme.capsuleColor
  colorFg: resultState === "error" ? root.theme.mError : resultState === "success" ? root.theme.mPrimary : root.theme.mOnSurface
  colorBorder: "transparent"
  colorBorderHover: "transparent"
  border.color: root.theme.capsuleBorderColor
  border.width: root.theme.capsuleBorderWidth
  enabled: !!marker && marker.canMark

  icon: resultState === "success" ? "pointer-check" : resultState === "error" ? "pointer-x" : "pointer-exclamation"
  tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen ? screen.name : "")
  tooltipText: {
    if (!pluginApi)
      return "Touchpad Incident";
    if (!marker)
      return pluginApi.tr("tooltip.unavailable");
    if (marker.busy)
      return pluginApi.tr("tooltip.busy");
    if (marker.coolingDown)
      return pluginApi.tr("tooltip.cooldown");
    return pluginApi.tr("tooltip.mark");
  }

  onClicked: {
    if (marker)
      marker.markIncident();
  }
}
