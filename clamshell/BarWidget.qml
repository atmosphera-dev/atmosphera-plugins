import QtQuick
import Quickshell
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    tooltipApi: root.pluginApi

    property ShellScreen screen
    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)
    property string widgetId: ""
    property string section: ""
    property int sectionWidgetIndex: -1
    property int sectionWidgetsCount: 0

    readonly property var cfg: pluginApi?.pluginSettings || ({})
    readonly property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
    readonly property bool alwaysShowBarWidget: cfg.alwaysShowBarWidget !== undefined
        ? cfg.alwaysShowBarWidget
        : (defaults.alwaysShowBarWidget !== undefined ? defaults.alwaysShowBarWidget : false)

    readonly property var main: pluginApi ? pluginApi.mainInstance : null
    readonly property bool isActive: !!main && main.enabled && main.externalPresent
    readonly property bool isDisabled: !main || !main.enabled
    readonly property string stateText: main?.stateLabel ? main.stateLabel() : pluginApi?.tr("state.disabled")
    readonly property string outputsText: main?.outputSummary ? main.outputSummary() : ""

    visible: root.alwaysShowBarWidget || (!!main && main.inhibitorActive)
    icon: "device-desktop"
    tooltipText: outputsText ? stateText + "\n" + outputsText : stateText
    tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
    baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
    applyUiScale: false
    customRadius: root.theme.radiusL
    colorBg: root.theme.capsuleColor
    colorFg: root.isActive ? root.theme.mPrimary : (root.isDisabled ? root.theme.mOnSurfaceVariant : root.theme.mSecondary)

    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    onClicked: {
        if (root.main) {
            root.main.toggle(pluginApi);
        }
    }

    onRightClicked: root.pluginApi?.showContextMenu(root, [])
}
