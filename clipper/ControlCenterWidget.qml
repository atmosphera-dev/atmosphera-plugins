import QtQuick
import Quickshell
import qs.Widgets

AtmoIconButtonHot {
    id: root
    property ShellScreen screen
    property var pluginApi: null

    icon: "clipboard-data"
    tooltipText: pluginApi?.tr("bar.tooltip")

    onClicked: {
        if (pluginApi) {
            pluginApi.togglePanel(screen);
        }
    }

    onRightClicked: root.pluginApi?.openSettings(root)
}
