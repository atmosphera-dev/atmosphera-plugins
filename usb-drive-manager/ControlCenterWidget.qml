import QtQuick
import Quickshell
import qs.Commons
import qs.Widgets

AtmoIconButtonHot {
    id: root
    tooltipApi: root.pluginApi

    property var pluginApi: null
    property ShellScreen screen

    readonly property var mainInstance: pluginApi?.mainInstance

    icon: "usb"
    tooltipText: mainInstance?.buildTooltip()

    onClicked: {
        if (mainInstance) {
            mainInstance.refreshDevices()
        }
        if (pluginApi?.openPanel) {
            pluginApi.openPanel(screen, root)
        }
    }

    onRightClicked: {
        root.openWidgetMenu()
    }

    function openWidgetMenu() {
        root.pluginApi?.showContextMenu(root, () => [
            {
                "label": pluginApi?.tr("context.open"),
                "id": "open-panel",
                "icon": "apps"
            },
            {
                "label": pluginApi?.tr("context.refresh"),
                "id": "refresh",
                "icon": "refresh"
            },
            {
                "label": pluginApi?.tr("context.unmount-all"),
                "id": "unmount-all",
                "icon": "plug-connected-x"
            },
            {
                "label": pluginApi?.tr("context.eject-all"),
                "id": "eject-all",
                "icon": "player-eject"
            }
        ], action => {
            if (action === "open-panel") {
                mainInstance?.refreshDevices()
                if (pluginApi?.openPanel) pluginApi.openPanel(screen, root)
            } else if (action === "refresh") {
                mainInstance?.refreshDevices()
            } else if (action === "unmount-all") {
                mainInstance?.unmountAll(pluginApi?.settingsContext)
            } else if (action === "eject-all") {
                mainInstance?.ejectAll(pluginApi?.settingsContext)
            }
        })
    }
}
