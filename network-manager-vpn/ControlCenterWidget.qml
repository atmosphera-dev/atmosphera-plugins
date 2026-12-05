import QtQuick
import Quickshell
import qs.Widgets

AtmoIconButtonHot {
    id: themeRoot
    readonly property var theme: pluginApi?.theme ?? null
    tooltipApi: pluginApi
    property ShellScreen screen
    property var pluginApi: null

    readonly property var main: pluginApi?.mainInstance ?? ({})
    readonly property real connectedCount: main.connectedCount ?? 0
    readonly property bool isLoading: main.isLoading ?? false
    readonly property var pluginSettings: pluginApi?.pluginSettings ?? ({})
    readonly property string connectedColor: pluginSettings.connectedColor
    readonly property string disconnectedColor: pluginSettings.disconnectedColor 

    icon: isLoading ? "reload" : connectedCount > 0 ? "shield-lock" : "shield"
    tooltipText: connectedCount > 0
        ? pluginApi?.tr("common.connected")
        : pluginApi?.tr("common.disconnected")

    colorFg: {
        const key = connectedCount > 0 ? connectedColor : disconnectedColor;
        if (!key || key === "none") return themeRoot.theme.mPrimary;
        return themeRoot.theme.resolveColorKeyOptional(key) ?? themeRoot.theme.mPrimary;
    }

    onClicked: pluginApi?.togglePanel(screen, this)
}