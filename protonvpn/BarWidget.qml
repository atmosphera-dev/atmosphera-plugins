import QtQuick
import Quickshell
import qs.Commons
import qs.Modules.Bar.Extras
import qs.Services.UI

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)
    property ShellScreen screen
    property string widgetId: ""
    property string section: ""
    property int sectionWidgetIndex: -1
    property int sectionWidgetsCount: 0

    readonly property var pluginSettings: pluginApi?.pluginSettings ?? ({})
    readonly property var main: pluginApi?.mainInstance ?? ({})

    readonly property string screenName: screen?.name ?? ""
    readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
    readonly property bool isBarVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")

    readonly property string displayMode: pluginSettings.displayMode ?? "alwaysShow"
    readonly property string connectedColor: pluginSettings.connectedColor ?? "primary"
    readonly property string disconnectedColor: pluginSettings.disconnectedColor ?? "none"

    readonly property string vpnStatus: main.vpnStatus ?? "unknown"
    readonly property bool connected: vpnStatus === "connected"
    readonly property bool isLoading: main.isLoading ?? false

    readonly property string pillIcon: {
        if (isLoading) return "reload";
        if (connected) return "shield-lock";
        return "shield";
    }

    readonly property string pillText: {
        if (isLoading) return "";
        if (connected) return main.serverName ?? "";
        return "";
    }

    readonly property string activeColor: connected ? connectedColor : disconnectedColor

    implicitWidth: pill.width
    implicitHeight: pill.height

    BarPill {
        id: pill
        tooltipApi: root.pluginApi
        barLayout: root.layout
        screen: root.screen
        oppositeDirection: root.layout?.pillOppositeDirection ?? BarService.getPillDirection(root)
        autoHide: false

        icon: root.pillIcon
        text: root.pillText
        tooltipText: {
            if (root.connected) {
                const loc = root.main.serverLocation ?? "";
                const proto = root.main.protocol ?? "";
                const parts = [];
                if (loc) parts.push(loc);
                if (proto) parts.push(proto.toUpperCase());
                return parts.join(" · ");
            }
            return pluginApi?.tr("bar.disconnected-state");
        }

        customIconColor: root.theme.resolveColorKeyOptional(root.activeColor)
        customTextColor: root.theme.resolveColorKeyOptional(root.activeColor)

        forceOpen: !root.isBarVertical && root.displayMode === "alwaysShow"
        forceClose: root.isBarVertical || root.displayMode === "alwaysHide"

        onClicked: {
            if (pluginApi)
                pluginApi.openPanel(root.screen, pill);
        }

        onRightClicked: {
            root.pluginApi?.showContextMenu(pill, []);
        }
    }
}
