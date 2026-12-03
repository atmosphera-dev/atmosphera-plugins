import QtQuick
import Quickshell
import qs.Widgets

AtmoIconButtonHot {
    id: root
    tooltipApi: root.pluginApi

    property ShellScreen screen
    property var pluginApi: null

    icon: "file-text"
    tooltipText: pluginApi?.tr("bar_widget.tooltip") || "Scratchpad"

    onClicked: {
        if (pluginApi) {
            pluginApi.togglePanel(screen);
        }
    }

    onRightClicked: root.pluginApi?.openSettings(root)
}
