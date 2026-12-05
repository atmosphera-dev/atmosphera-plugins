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
    property var cfg: pluginApi?.pluginSettings ?? ({})
    property var defaults: pluginApi?.manifest?.metadata?.defaultSettings ?? ({})

    readonly property string outputName: screen?.name ?? ""
    readonly property var backend: pluginApi?.mainInstance
    readonly property string currentTransform: backend?.transformForOutput(outputName) ?? "Normal"
    readonly property string configuredIcon: cfg.iconName ?? defaults.iconName ?? "rotate-cw"
    readonly property bool showTransformInTooltip: cfg.showTransformInTooltip ?? defaults.showTransformInTooltip ?? true

    icon: backend?.buttonUsesManualRotate(pluginApi?.settingsContext) ? configuredIcon : (backend?.buttonIconName(pluginApi?.settingsContext) ?? "screen-rotation")
    visible: backend?.buttonVisible(outputName, pluginApi?.settingsContext) ?? false
    enabled: backend?.buttonEnabled(outputName, pluginApi?.settingsContext) ?? false
    tooltipText: backend?.buttonUsesManualRotate(pluginApi?.settingsContext)
        ? (showTransformInTooltip
            ? "Rotate display · Current: " + (backend?.transformLabel(currentTransform) ?? "Normal")
            : "Rotate display")
        : (backend?.buttonTooltip(outputName, pluginApi?.settingsContext) ?? "Auto-rotate")
    tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
    baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
    applyUiScale: false
    customRadius: root.theme.radiusL
    colorBg: root.theme.capsuleColor
    colorFg: root.theme.mOnSurfaceVariant
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    onClicked: backend?.activatePrimaryButton(outputName, pluginApi?.settingsContext)
    onRightClicked: root.openWidgetMenu()

    Component.onCompleted: backend?.refreshTransform(outputName, pluginApi?.settingsContext)
    onScreenChanged: backend?.refreshTransform(outputName, pluginApi?.settingsContext)

    function openWidgetMenu() {
        pluginApi?.showContextMenu(root, () => [
            {
                "label": backend?.buttonUsesManualRotate(pluginApi?.settingsContext) ? "Rotate now" : "Toggle rotation lock",
                "id": "rotate",
                "icon": backend?.buttonUsesManualRotate(pluginApi?.settingsContext) ? configuredIcon : (backend?.buttonIconName(pluginApi?.settingsContext) ?? "screen-rotation")
            },
            {
                "label": "Rotate manually",
                "id": "manual-rotate",
                "icon": configuredIcon
            },
            {
                "label": "Refresh state",
                "id": "refresh",
                "icon": "refresh"
            }
        ], action => {
            if (action === "rotate")
                backend?.activatePrimaryButton(outputName, pluginApi?.settingsContext)
            else if (action === "manual-rotate")
                backend?.cycleTransform(outputName, pluginApi?.settingsContext)
            else if (action === "refresh")
                backend?.refreshTransform(outputName, pluginApi?.settingsContext)
        })
    }
}
