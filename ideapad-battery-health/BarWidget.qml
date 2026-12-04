import Quickshell
import qs.Widgets

AtmoIconButton {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)

  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  property var cfg: pluginApi?.pluginSettings || ({})
  property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})

  readonly property string iconColorKey: cfg.iconColor ?? defaults.iconColor

  readonly property var preservationMode: pluginApi?.pluginSettings?.preservationMode

  icon: root.preservationMode == 1 ? "battery-vertical-eco" : "battery-vertical-charging"
  baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
  applyUiScale: false
  customRadius: root.theme.radiusL
  colorBg: root.theme.capsuleColor
  colorFg: root.theme.resolveColorKey(iconColorKey)

  border.color: root.theme.capsuleBorderColor
  border.width: root.theme.capsuleBorderWidth

  onClicked: {
    if (pluginApi) {
      pluginApi.openPanel(root.screen, this);
    }
  }
}
