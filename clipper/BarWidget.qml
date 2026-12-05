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

    icon: "clipboard-data"
    tooltipText: pluginApi?.tr("bar.tooltip")
    tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
    baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
    applyUiScale: false
    customRadius: root.theme.radiusL

    colorBg: root.theme.capsuleColor
    colorFg: root.theme.mOnSurface
    colorBgHover: root.theme.mHover
    colorFgHover: root.theme.mOnHover
    colorBorder: "transparent"
    colorBorderHover: "transparent"

    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    function openWidgetMenu() {
        pluginApi?.showContextMenu(root, () => [
            {
                "label": pluginApi?.tr("context.toggle"),
                "id": "toggle-clipper",
                "icon": "clipboard"
            }
        ], action => {
            if (action === "toggle-clipper") {
                if (pluginApi?.togglePanel) {
                    pluginApi.togglePanel(screen);
                }
            }
        });
    }

    onClicked: {
        if (pluginApi?.openPanel) {
            pluginApi.openPanel(screen, this);
        }
    }

    onRightClicked: {
        root.openWidgetMenu();
    }
}
