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

    property var defaults: pluginApi?.manifest?.metadata?.defaultSettings
    readonly property string iconColorKey: pluginApi?.pluginSettings.iconColor ?? defaults.iconColor ?? "mPrimary"

    icon: "coin"
    tooltipText: pluginApi?.tr("widget.tooltip")
    tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
    baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
    applyUiScale: false
    colorFg: root.theme.resolveColorKey(iconColorKey)
    customRadius: root.theme.radiusL
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    transformOrigin: Item.Center
    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }

    onClicked: {
        // bounce effect
        root.scale = 1.2
        bounceBack.start()

        // open panel
        if (pluginApi && pluginApi.openPanel) {
            pluginApi.openPanel(root.screen, root)
        }
    }

    Timer {
        id: bounceBack
        interval: 100
        running: false
        repeat: false
        onTriggered: { root.scale = 1.0 }
    }
}
