import QtQuick
import Quickshell
import qs.Commons
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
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
    baseSize: root.layout?.capsuleHeight ?? Style.getCapsuleHeightForScreen(screen?.name)
    applyUiScale: false
    customRadius: Style.radiusL

    colorBg: Style.capsuleColor
    colorFg: AtmoColor.mOnSurface
    colorBgHover: AtmoColor.mHover
    colorFgHover: AtmoColor.mOnHover
    colorBorder: "transparent"
    colorBorderHover: "transparent"

    border.color: Style.capsuleBorderColor
    border.width: Style.capsuleBorderWidth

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
