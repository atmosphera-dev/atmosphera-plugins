import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.UI
import qs.Services.System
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

    // Bar positioning properties
    readonly property string screenName: screen ? screen.name : ""
    readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
    readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
    readonly property real barHeight: root.layout?.barHeight ?? root.theme.getBarHeightForScreen(screenName)
    readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
    readonly property real barFontSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)

    readonly property var mainInstance: pluginApi?.mainInstance
    readonly property bool hideInactive:
        pluginApi?.pluginSettings?.hideInactive ??
        pluginApi?.manifest?.metadata?.defaultSettings?.hideInactive ??
        false

    property var cfg: pluginApi?.pluginSettings || ({})
    property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
    readonly property string iconColorKey: cfg.iconColor ?? defaults.iconColor ?? "none"
    readonly property color iconColor: root.theme.resolveColorKey(iconColorKey)

    readonly property bool shouldShow: !hideInactive || (mainInstance?.isRecording ?? false) || (mainInstance?.isPending ?? false) || (mainInstance?.isReplaying ?? false)

    visible: true
    opacity: shouldShow ? 1.0 : 0.0
    implicitWidth: shouldShow ? baseSize : 0
    implicitHeight: shouldShow ? baseSize : 0

    Behavior on opacity {
        NumberAnimation { duration: root.theme.animationNormal }
    }

    Behavior on implicitWidth {
        NumberAnimation { duration: root.theme.animationNormal }
    }

    Behavior on implicitHeight {
        NumberAnimation { duration: root.theme.animationNormal }
    }

    enabled: mainInstance?.isAvailable ?? false
    icon: "camera-video"
    tooltipApi: root.pluginApi
    tooltipText: mainInstance?.buildTooltip()
    tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection()
    baseSize: root.capsuleHeight
    applyUiScale: false
    customRadius: root.theme.radiusL
    colorBg: (mainInstance?.isRecording || mainInstance?.isPending) ? root.theme.mPrimary : (mainInstance?.isReplaying ? Qt.alpha(root.theme.mSecondary, 0.25) : root.theme.capsuleColor)
    colorFg: (mainInstance?.isRecording || mainInstance?.isPending) ? root.theme.mOnPrimary : (mainInstance?.isReplaying ? root.theme.mSecondary : root.iconColor)
    colorBorder: "transparent"
    colorBorderHover: "transparent"
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    onClicked: root.toggleRecording()

    function prepareCapture(onPrepared) {
        return pluginApi?.prepareCapture?.(root, onPrepared) ?? false;
    }

    function toggleRecording() {
        if (!enabled) {
            root.pluginApi?.showToast?.(root, { kind: "error", title: pluginApi.tr("messages.not-installed"),
                description: pluginApi.tr("messages.not-installed-desc") })
            return
        }

        if (mainInstance) {
            const wasActive = mainInstance.isRecording || mainInstance.isPending;
            mainInstance.toggleRecording(pluginApi.settingsContext, root.prepareCapture)
            if (wasActive && !mainInstance.isRecording && !mainInstance.isPending) {
                // Recording was stopped, close control center if open
                root.pluginApi?.requestShellPanel?.(root, "controlCenter", { action: "close" })
            }
        }
    }

    onRightClicked: {
        root.openWidgetMenu();
    }


    function openWidgetMenu() {
        root.pluginApi?.showContextMenu(root, () => {
            const items = [];

            // Replay controls (only when replay is enabled)
            if (cfg.replayEnabled ?? defaults.replayEnabled ?? false) {
                if (mainInstance?.isReplaying) {
                    items.push({
                        "label": pluginApi.tr("messages.save-replay"),
                        "id": "save-replay",
                        "icon": "device-floppy"
                    });
                    items.push({
                        "label": pluginApi.tr("messages.stop-replay"),
                        "id": "stop-replay",
                        "icon": "stop"
                    });
                } else {
                    items.push({
                        "label": pluginApi.tr("messages.start-replay"),
                        "id": "start-replay",
                        "icon": "player-play"
                    });
                }
            }

            return items;
        }, action => {
            if (action === "start-replay" && mainInstance) {
                mainInstance.startReplay(pluginApi.settingsContext);
            } else if (action === "stop-replay" && mainInstance) {
                mainInstance.stopReplay();
            } else if (action === "save-replay" && mainInstance) {
                mainInstance.saveReplay();
            }
        });
    }

}
