import Quickshell
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  tooltipApi: root.pluginApi

  property var cfg: pluginApi?.pluginSettings || ({})
  property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
  readonly property string iconColorKey: cfg.iconColor ?? defaults.iconColor ?? "none"
  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  property ShellScreen screen
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0
  property string widgetId: ""

  baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
  border.color: root.theme.capsuleBorderColor
  border.width: root.theme.capsuleBorderWidth
  colorBg: root.theme.capsuleColor
  colorFg: root.theme.resolveColorKey(iconColorKey)
  customRadius: root.theme.radiusL
  icon: "cards"
  tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
  tooltipText: pluginApi?.tr("widget.tooltip")

  onClicked: {
    if (pluginApi) {
      root.pluginApi?.mainInstance.toggle(root.pluginApi, root.screen);
    }
  }
  onRightClicked: pluginApi?.showContextMenu(root, [])

}
