import QtQuick
import Quickshell
import qs.Widgets

AtmoIconButtonHot {
    tooltipApi: pluginApi
    property ShellScreen screen
    property var pluginApi: null

    icon: "sparkles"
    tooltipText: pluginApi?.tr("widget.tooltip")
    onClicked: {
        if (pluginApi) {
            pluginApi.togglePanel(screen)
        }
    }
}