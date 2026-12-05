import QtQuick
import Quickshell
import qs.Commons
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

  readonly property string iconColorKey: pluginApi?.pluginSettings?.iconColor || pluginApi?.manifest?.metadata?.defaultSettings?.iconColor || "primary"

  icon: "power"
  tooltipText: pluginApi?.tr("widget.tooltip")
  tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
  baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
  applyUiScale: false
  customRadius: root.theme.radiusL

  colorBg: root.theme.capsuleColor
  colorFg: root.theme.resolveColorKey(iconColorKey)
  colorBgHover: root.theme.mHover
  colorFgHover: root.theme.mOnHover
  colorBorder: "transparent"
  colorBorderHover: "transparent"
  border.color: root.theme.capsuleBorderColor
  border.width: root.theme.capsuleBorderWidth

  onClicked: {
    Logger.i("Somnus", "Bar button pressed");
    pluginApi?.mainInstance?.togglePanel?.(screen, pluginApi);
  }

  onRightClicked: pluginApi?.showContextMenu(root, [])
}
