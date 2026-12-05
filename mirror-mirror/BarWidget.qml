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

  readonly property bool mirroring: pluginApi?.mainInstance?.mirroringActive ?? false
  readonly property string screenName: screen?.name ?? ""

  baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
  applyUiScale: false
  customRadius: root.theme.radiusL
  icon: "screen-share"
  tooltipText: mirroring
    ? pluginApi?.tr("bar.tooltip.active")
    : pluginApi?.tr("bar.tooltip.inactive")
  tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screenName)

  colorBg: mirroring ? root.theme.mError : root.theme.capsuleColor
  colorFg: mirroring ? root.theme.mOnError : root.theme.mOnSurface
  colorBgHover: mirroring ? root.theme.mError : root.theme.mHover
  colorFgHover: mirroring ? root.theme.mOnError : root.theme.mOnHover
  colorBorder: mirroring ? root.theme.mError : root.theme.capsuleBorderColor
  colorBorderHover: mirroring ? root.theme.mError : root.theme.capsuleBorderColor

  onClicked: {
    pluginApi?.openPanel(root.screen, root);
  }
}
