import QtQuick
import QtQuick.Controls
import Quickshell
import qs.Modules.Bar.Extras
import qs.Services.UI

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var cfg: pluginApi?.pluginSettings || ({})
  property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
  readonly property string platform: cfg.platform ?? defaults.platform
  readonly property var main: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

  property string requestLabel: platform === 'gitlab' ? pluginApi?.tr("panel.mr") : pluginApi?.tr("panel.pr")
  property string tooltipText: pluginApi?.tr("widget.tooltip", {
                                               issues: main?.issuesCount ?? 0,
                                               requestCount: main?.prsCount ?? 0,
                                               requestLabel
                                             })
  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  property ShellScreen screen
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0
  property string section: ""
  property string widgetId: ""

  implicitWidth: pill.width
  implicitHeight: pill.height

  BarPill {
    id: pill
    tooltipApi: root.pluginApi
    barLayout: root.layout

    autoHide: false
    customIconColor: root.theme.resolveColorKeyOptional(root.iconColorKey)
    customTextColor: root.theme.resolveColorKeyOptional(root.textColorKey)
    forceClose: isBarVertical || root.displayMode === "alwaysHide" || text === ""
    forceOpen: !isBarVertical && root.displayMode === "alwaysShow"
    icon: platform === 'gitlab' ? 'brand-gitlab' : "brand-github"
    oppositeDirection: root.layout?.pillOppositeDirection ?? BarService.getPillDirection(root)
    screen: root.screen
    tooltipText: root.tooltipText

    onClicked: {
      if (pluginApi) {
        pluginApi.openPanel(root.screen, this);
      }
    }
    onRightClicked: pluginApi?.showContextMenu(root, [])
  }
}
