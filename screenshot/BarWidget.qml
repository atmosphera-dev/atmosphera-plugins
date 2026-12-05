import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Services.UI
import qs.Services.System
import qs.Services.Compositor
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

    icon: "camera"
    tooltipApi: root.pluginApi
    tooltipText: pluginApi?.tr("tooltip")
    tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection()
    baseSize: root.layout?.capsuleHeight ?? root.theme.capsuleHeight
    applyUiScale: false
    customRadius: root.theme.radiusL
    colorBg: root.theme.capsuleColor
    colorFg: root.theme.mOnSurface
    colorBorder: "transparent"
    colorBorderHover: "transparent"
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    readonly property string screenshotMode: 
        pluginApi?.pluginSettings?.mode || 
        pluginApi?.manifest?.metadata?.defaultSettings?.mode || 
        "region"

    ScreenshotHelper {
        id: helper
        notify: (kind, key, icon) => root.pluginApi?.showToast?.(root, {
            kind: kind, title: root.pluginApi.tr("notification.title"),
            description: root.pluginApi.tr(key), icon: icon, durationMs: 3000
        })
    }

    onClicked: {
        helper.takeScreenshot(root.screenshotMode);
    }

    onRightClicked: {
        root.openWidgetMenu();
    }

    function openWidgetMenu() {
        root.pluginApi?.showContextMenu(root, () => {
            const items = [
                {
                    "label": pluginApi?.tr("tooltip"),
                    "id": "take-screenshot",
                    "icon": "camera"
                }
            ];

            if (CompositorService.isHyprland) {
                items.push({
                    "label": pluginApi?.tr("actions.active-window"),
                    "id": "take-screenshot-active-window",
                    "icon": "window"
                });

                items.push({
                    "label": pluginApi?.tr("actions.active-screen"),
                    "id": "take-screenshot-active-screen",
                    "icon": "screen-share"
                });
            }

            return items;
        }, action => {
            if (action === "take-screenshot") {
                helper.takeScreenshot(root.screenshotMode);
            } else if (action === "take-screenshot-active-window") {
                helper.takeScreenshot("active-window");
            } else if (action === "take-screenshot-active-screen") {
                helper.takeScreenshot("active-screen");
            }
        });
    }
}
