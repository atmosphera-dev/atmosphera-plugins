import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Widgets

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

    readonly property var main: pluginApi ? pluginApi.mainInstance : null
    readonly property bool active: main ? main.running : false
    readonly property string activeId: main ? main.activeServerId : ""
    readonly property var servers: main ? main.servers : []
    readonly property int latencyMs: main ? main.healthLatencyMs : -1
    readonly property string degraded: main ? main.healthStatus : "ok"
    readonly property bool showPing: main ? main.showPingInBar : true
    readonly property bool showTraffic: main ? main.showTrafficInBar : false

    readonly property string serverName: {
        if (!active) return ""
        const list = servers || []
        for (let i = 0; i < list.length; ++i)
            if (list[i].id === activeId) return list[i].name || ""
        return ""
    }

    readonly property color tintColor: {
        if (!active) return root.theme.mOnSurfaceVariant
        if (degraded === "failed" || degraded === "error") return root.theme.mError
        if (degraded === "degraded") return root.theme.mSecondary
        return root.theme.mPrimary
    }

    implicitWidth: row.implicitWidth + root.theme.margin2M
    // The vertical loader sizes itself from this implicit height, even during incubation.
    implicitHeight: root.layout?.barIsVertical ? row.implicitHeight : (root.layout?.barHeight ?? root.theme.barHeight)

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: root.theme.marginS

        AtmoIcon {
            icon: root.active ? "lock" : "lock-open"
            color: root.tintColor
            pointSize: root.theme.fontSizeM

            Behavior on color { ColorAnimation { duration: root.theme.animationFast } }
        }

        NText {
            readonly property string fallbackLabel: pluginApi ? pluginApi.tr("widget.label") : "VPN"
            text: root.active
                  ? (root.serverName.length ? root.serverName : fallbackLabel)
                  : fallbackLabel
            color: root.tintColor
            pointSize: root.layout?.barFontSize ?? root.theme.barFontSize

            Behavior on color { ColorAnimation { duration: root.theme.animationFast } }
        }

        // Ping pip: small dot + ms when running and we have a latency
        Item {
            visible: root.showPing && root.active && root.latencyMs > 0
            Layout.preferredWidth: pingRow.implicitWidth
            Layout.preferredHeight: pingRow.implicitHeight

            RowLayout {
                id: pingRow
                anchors.centerIn: parent
                spacing: root.theme.marginXXS

                Rectangle {
                    width: root.theme.marginS; height: root.theme.marginS; radius: width / 2
                    color: root.main ? root.main.pingColor(root.latencyMs) : root.theme.mPrimary
                }
                NText {
                    text: pluginApi
                          ? pluginApi.tr("widget.latency-ms", { ms: root.latencyMs })
                          : root.latencyMs + "ms"
                    color: root.theme.mOnSurfaceVariant
                    pointSize: root.theme.fontSizeXS
                    font.family: "JetBrains Mono, monospace"
                }
            }
        }

        // Traffic speed: down/up in compact form
        NText {
            visible: root.showTraffic && root.active && root.main !== null
            text: root.main
                  ? (pluginApi
                     ? pluginApi.tr("widget.traffic", {
                         down: root.main.formatBytes(root.main.trafficRecv),
                         up:   root.main.formatBytes(root.main.trafficSent)
                       })
                     : "↓ " + root.main.formatBytes(root.main.trafficRecv)
                       + " ↑ " + root.main.formatBytes(root.main.trafficSent))
                  : ""
            color: root.theme.mOnSurfaceVariant
            pointSize: root.theme.fontSizeXS
            font.family: "JetBrains Mono, monospace"
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: if (pluginApi) pluginApi.openPanel(root.screen, root)
    }
}
