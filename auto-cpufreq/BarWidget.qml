import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Widgets
import qs.Services.System

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)
    property ShellScreen screen: null
    property string widgetId: ""
    property string section: ""
    property int sectionWidgetIndex: -1
    property int sectionWidgetsCount: 0

    property var cfg:      pluginApi?.pluginSettings || ({})
    property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})

    // ── Per-screen bar properties ─────────────────────────────────────────────
    readonly property string screenName:    screen?.name ?? ""
    readonly property string barPosition:   root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
    readonly property bool   isBarVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
    readonly property real   capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
    readonly property real   barFontSize:   root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)
    readonly property string fixedFont:     Settings.data?.ui?.fontFixed ?? "monospace"
    readonly property bool   compact:       cfg.compactMode ?? defaults.compactMode ?? false

    // ── State ─────────────────────────────────────────────────────────────────
    readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
    readonly property string governor: settingsConsumer?.governor ?? "\u2014"
    readonly property string turboState: settingsConsumer?.turboState ?? "\u2014"
    readonly property bool daemonRunning: settingsConsumer?.daemonRunning ?? false
    readonly property string forceOverride: settingsConsumer?.forceOverride ?? "default"

    readonly property color govColor: {
        if (governor === "performance") return root.theme.mTertiary
        if (governor === "powersave")   return root.theme.mPrimary
        return root.theme.mOnSurface
    }

    // ── Widget dimensions ─────────────────────────────────────────────────────
    readonly property real contentWidth: compact
        ? capsuleHeight
        : (content.implicitWidth + root.theme.marginM * 2)
    readonly property real contentHeight: capsuleHeight

    implicitWidth:  contentWidth
    implicitHeight: contentHeight

    function setForce(mode) { settingsConsumer?.setForce(mode); }
    function setTurbo(mode) { settingsConsumer?.setTurbo(mode); }

    // ── Visual capsule (correct noctalia pattern) ─────────────────────────────
    Rectangle {
        id: visualCapsule
        x: root.theme.pixelAlignCenter(parent.width, width)
        y: root.theme.pixelAlignCenter(parent.height, height)
        width:  root.contentWidth
        height: root.contentHeight
        radius: root.theme.radiusL
        color:  mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
        border.color: root.theme.capsuleBorderColor
        border.width: root.theme.capsuleBorderWidth

        RowLayout {
            id: content
            anchors.centerIn: parent
            spacing: root.theme.marginS

            AtmoIcon {
                icon: "cpu"
                color: mouseArea.containsMouse ? root.theme.mOnHover : root.govColor
                pointSize: root.theme.fontSizeM
                applyUiScale: false
            }

            ColumnLayout {
                visible: !root.compact
                spacing: root.theme.marginXXXS
                Layout.rightMargin: root.theme.marginS

                NText {
                    text: root.governor
                    pointSize: root.barFontSize
                    font.family: root.fixedFont
                    font.weight: Font.Bold
                    color: mouseArea.containsMouse ? root.theme.mOnHover : root.govColor
                }

                NText {
                    visible: root.turboState !== "—"
                    text: pluginApi?.tr("widget.turbo-label", { state: root.turboState })
                    pointSize: root.barFontSize * 0.85
                    color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurfaceVariant
                }
            }
        }
    }

    // ── Context menu ──────────────────────────────────────────────────────────
    function openWidgetMenu() {
        pluginApi?.showContextMenu(root, () => [
            { "label": pluginApi.tr("menu.force-performance"), "id": "force-performance", "icon": "gauge", "enabled": root.daemonRunning },
            { "label": pluginApi.tr("menu.force-powersave"),   "id": "force-powersave",   "icon": "leaf", "enabled": root.daemonRunning },
            { "label": pluginApi.tr("menu.force-reset"),       "id": "force-reset",       "icon": "refresh", "enabled": root.forceOverride !== "default" },
            { "label": pluginApi.tr("menu.turbo-on"),          "id": "turbo-on",          "icon": "bolt", "enabled": root.daemonRunning },
            { "label": pluginApi.tr("menu.turbo-off"),         "id": "turbo-off",         "icon": "bolt", "enabled": root.daemonRunning },
            { "label": pluginApi.tr("menu.turbo-auto"),        "id": "turbo-auto",        "icon": "cpu", "enabled": root.daemonRunning }
        ], action => {
            if      (action === "force-performance") root.setForce("performance")
            else if (action === "force-powersave")   root.setForce("powersave")
            else if (action === "force-reset")       root.setForce("reset")
            else if (action === "turbo-on")          root.setTurbo("always")
            else if (action === "turbo-off")         root.setTurbo("never")
            else if (action === "turbo-auto")        root.setTurbo("auto")
        })
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton)
                pluginApi?.togglePanel(root.screen, root)
            else
                root.openWidgetMenu()
        }
        onEntered: root.pluginApi?.showTooltip?.(root, root.governor + " · turbo: " + root.turboState)
        onExited:  root.pluginApi?.hideTooltip?.(root)
    }
}
