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

    property var cfg:      pluginApi?.pluginSettings                      || ({})
    property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})

    // Use "none" as sentinel — when none, omit colorFg so Noctalia's color scheme applies
    property string iconColorKey: cfg.iconColor ?? "none"
    readonly property color iconColor: root.theme.resolveColorKey(iconColorKey)
    readonly property bool hasCustomColor: iconColorKey !== "none"

    icon: "sparkles"
    tooltipText: pluginApi?.tr("widget.tooltip")
    tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
    baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
    customRadius: root.theme.radiusL
    colorBg: root.theme.capsuleColor
    colorFg: hasCustomColor ? iconColor : root.theme.mOnSurface
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    onClicked: {
        if (pluginApi) {
            pluginApi.openPanel(root.screen, this)
        }
    }

    onRightClicked: pluginApi?.showContextMenu(root, [])
}
