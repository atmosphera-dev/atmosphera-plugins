import Quickshell
import qs.Commons
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
    id: root

    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)
    property ShellScreen screen
    property string widgetId: ""
    property string section: ""
    property int sectionWidgetIndex: -1
    property int sectionWidgetsCount: 0

    readonly property var mainInstance: pluginApi?.mainInstance
    readonly property var settingsConsumer: mainInstance?.settingsConsumerFor(pluginApi?.settingsContext)
    property bool keyboardActive: mainInstance?.keyboardActive ?? false
    property bool available: settingsConsumer?.available ?? false

    readonly property var pluginDefaults: pluginApi?.manifest?.metadata?.defaultSettings ?? ({})
    readonly property bool hideWhenUnavailable: pluginApi?.pluginSettings?.hideWhenUnavailable ?? pluginDefaults.hideWhenUnavailable ?? false
    readonly property bool disableHoverIcon: pluginApi?.pluginSettings?.disableHoverIcon ?? pluginDefaults.disableHoverIcon ?? false

    readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screen?.name ?? "")
    readonly property bool flipHoverIcons: barPosition === "bottom"
    readonly property bool isVerticalBar: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")

    visible: available || !hideWhenUnavailable

    icon: !available ? "alert-circle"
        : (hovering && !isVerticalBar && !disableHoverIcon
            ? (keyboardActive
                ? (flipHoverIcons ? "keyboard-show" : "keyboard-hide")
                : (flipHoverIcons ? "keyboard-hide" : "keyboard-show"))
            : (keyboardActive ? "keyboard" : "keyboard-off"))
    tooltipText: !available
        ? pluginApi?.tr(settingsConsumer?.unavailableTooltipKey ?? "tooltip.detecting")
        : (keyboardActive ? pluginApi?.tr("tooltip.active") : pluginApi?.tr("tooltip.hidden"))
    tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
    baseSize: root.layout?.capsuleHeight ?? Style.getCapsuleHeightForScreen(screen?.name)
    applyUiScale: false
    customRadius: Style.radiusL
    colorBg: Style.capsuleColor
    colorFg: !available ? AtmoColor.mError : (keyboardActive ? AtmoColor.mPrimary : AtmoColor.mOnSurfaceVariant)
    border.color: Style.capsuleBorderColor
    border.width: Style.capsuleBorderWidth

    onClicked: { if (available) settingsConsumer?.toggleKeyboard() }

    onRightClicked: {
        PanelService.showContextMenu(contextMenu, root, screen)
    }

    NPopupContextMenu {
        id: contextMenu

        model: [
            {
                "label": pluginApi?.tr("menu.settings"),
                "action": "widget-settings",
                "icon": "settings"
            }
        ]

        onTriggered: function(action) {
            contextMenu.close()
            PanelService.closeContextMenu(screen)
            if (action === "widget-settings") {
                BarService.openPluginSettings(root.screen, pluginApi.manifest)
            }
        }
    }
}
