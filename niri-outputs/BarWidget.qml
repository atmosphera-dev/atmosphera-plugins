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

    readonly property string screenName: screen ? screen.name : ""

    baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
    applyUiScale: false
    icon: "device-desktop"
    tooltipText: pluginApi ? pluginApi.tr("panel.display-configuration") : "Display Configuration"
    tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screenName)

    colorBg: root.theme.capsuleColor
    colorFg: root.theme.mOnSurface
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth
    colorBorder: "transparent"
    colorBorderHover: "transparent"

    onClicked: pluginApi.openPanel(root.screen, this)
}
