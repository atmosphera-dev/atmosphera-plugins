import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.UI
import qs.Services.System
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

    // Bar positioning properties
    readonly property string screenName: screen ? screen.name : ""
    readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
    readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
    readonly property real barHeight: root.layout?.barHeight ?? Style.getBarHeightForScreen(screenName)
    readonly property real capsuleHeight: root.layout?.capsuleHeight ?? Style.getCapsuleHeightForScreen(screenName)
    readonly property real barFontSize: root.layout?.barFontSize ?? Style.getBarFontSizeForScreen(screenName)

    readonly property var mainInstance: pluginApi?.mainInstance
    readonly property bool hideInactive:
        pluginApi?.pluginSettings?.hideInactive ??
        pluginApi?.manifest?.metadata?.defaultSettings?.hideInactive ??
        false

    property var cfg: pluginApi?.pluginSettings || ({})
    property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
    readonly property string iconColorKey: cfg.iconColor ?? defaults.iconColor ?? "none"
    readonly property color iconColor: AtmoColor.resolveColorKey(iconColorKey)

    readonly property bool shouldShow: !hideInactive || (mainInstance?.isRecording ?? false) || (mainInstance?.isPending ?? false) || (mainInstance?.isReplaying ?? false)

    visible: true
    opacity: shouldShow ? 1.0 : 0.0
    implicitWidth: shouldShow ? baseSize : 0
    implicitHeight: shouldShow ? baseSize : 0

    Behavior on opacity {
        NumberAnimation { duration: Style.animationNormal }
    }

    Behavior on implicitWidth {
        NumberAnimation { duration: Style.animationNormal }
    }

    Behavior on implicitHeight {
        NumberAnimation { duration: Style.animationNormal }
    }

    enabled: mainInstance?.isAvailable ?? false
    icon: "camera-video"
    tooltipText: mainInstance?.buildTooltip()
    tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection()
    baseSize: root.capsuleHeight
    applyUiScale: false
    customRadius: Style.radiusL
    colorBg: (mainInstance?.isRecording || mainInstance?.isPending) ? AtmoColor.mPrimary : (mainInstance?.isReplaying ? Qt.alpha(AtmoColor.mSecondary, 0.25) : Style.capsuleColor)
    colorFg: (mainInstance?.isRecording || mainInstance?.isPending) ? AtmoColor.mOnPrimary : (mainInstance?.isReplaying ? AtmoColor.mSecondary : root.iconColor)
    colorBorder: "transparent"
    colorBorderHover: "transparent"
    border.color: Style.capsuleBorderColor
    border.width: Style.capsuleBorderWidth

    onClicked: {
        if (!enabled) {
            ToastService.showError(pluginApi.tr("messages.not-installed"), pluginApi.tr("messages.not-installed-desc"))
            return
        }

        if (mainInstance) {
            mainInstance.toggleRecording(pluginApi.settingsContext)
            if (!mainInstance.isRecording && !mainInstance.isPending) {
                // Recording was stopped, close control center if open
                var controlCenter = PanelService.getPanel("controlCenterPanel", screen)
                if (controlCenter) {
                    controlCenter.close()
                }
            }
        }
    }

    onRightClicked: {
        PanelService.showContextMenu(contextMenu, root, screen);
    }


    NPopupContextMenu {
        id: contextMenu

        model: {
            var items = [];

            // Replay controls (only when replay is enabled)
            if (cfg.replayEnabled ?? defaults.replayEnabled ?? false) {
                if (mainInstance?.isReplaying) {
                    items.push({
                        "label": pluginApi.tr("messages.save-replay"),
                        "action": "save-replay",
                        "icon": "device-floppy"
                    });
                    items.push({
                        "label": pluginApi.tr("messages.stop-replay"),
                        "action": "stop-replay",
                        "icon": "stop"
                    });
                } else {
                    items.push({
                        "label": pluginApi.tr("messages.start-replay"),
                        "action": "start-replay",
                        "icon": "player-play"
                    });
                }
            }

            items.push({
                "label": I18n.tr("actions.widget-settings"),
                "action": "widget-settings",
                "icon": "settings"
            });

            return items;
        }

        onTriggered: action => {
            contextMenu.close();
            PanelService.closeContextMenu(screen);

            if (action === "widget-settings") {
                BarService.openPluginSettings(screen, pluginApi.manifest);
            } else if (action === "start-replay" && mainInstance) {
                mainInstance.startReplay(pluginApi.settingsContext);
            } else if (action === "stop-replay" && mainInstance) {
                mainInstance.stopReplay();
            } else if (action === "save-replay" && mainInstance) {
                mainInstance.saveReplay();
            }
        }
    }

}
