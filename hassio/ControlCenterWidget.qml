import QtQuick
import Quickshell
import qs.Widgets

AtmoIconButtonHot {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    tooltipApi: root.pluginApi

    property ShellScreen screen
    property var pluginApi: null
    readonly property var main: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

    readonly property string status: {
        if (!main || main.haToken === "")
            return "Unconfigured";
        if (main.authFailed)
            return "AuthFailed";
        if (main.authenticated)
            return "Connected";
        if (main.isReconnecting)
            return "Disconnected";
        return "Connecting";
    }

    icon: "smart-home"
    colorFg: {
        switch (status) {
            case "Connected": return root.theme.mPrimary;
            case "Connecting": return root.theme.mOnError;
            case "Disconnected": return root.theme.mError;
            case "AuthFailed": return root.theme.mError;
            default: return root.theme.mOnSurfaceVariant;
        }
    }

    tooltipText: {
        switch (status) {
            case "Connected": return pluginApi?.tr("widget.status_connected");
            case "Connecting": return pluginApi?.tr("widget.status_connecting");
            case "Disconnected": return pluginApi?.tr("widget.status_disconnected");
            case "AuthFailed": return pluginApi?.tr("widget.status_auth_failed");
            default: return pluginApi?.tr("widget.status_unconfigured");
        }
    }

    onClicked: {
        if (pluginApi)
            pluginApi.togglePanel(screen);
    }

    onRightClicked: pluginApi?.openSettings(root)

    SequentialAnimation on opacity {
        running: status === "Connecting"
        loops: Animation.Infinite

        NumberAnimation { to: 0.4; duration: 600; easing.type: Easing.InOutSine }
        NumberAnimation { to: 1.0; duration: 600; easing.type: Easing.InOutSine }
    }
}
