import QtQuick
import Quickshell
import qs.Widgets

AtmoIconButton {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    tooltipApi: root.pluginApi

    property var pluginApi: null
    property var screen: null
    
    tooltipText: pluginApi ? pluginApi.tr("panel.display-configuration") : "Displays"
    icon: "device-desktop"

    // Default styling (inactive)
    colorBg: root.theme.mSurfaceVariant
    colorFg: root.theme.mOnSurface

    onClicked: {
        if (pluginApi) {
            pluginApi.openPanel(root.screen, root)
        }
    }
}
