import QtQuick
import Quickshell
import qs.Widgets
import qs.Commons

AtmoIconButtonHot {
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
        if (!key || key === "none") return AtmoColor.mPrimary;
        return AtmoColor.resolveColorKeyOptional(key) ?? AtmoColor.mPrimary;
    }

    onClicked: pluginApi?.togglePanel(screen, this)
}