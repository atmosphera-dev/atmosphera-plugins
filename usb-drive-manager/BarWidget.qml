import QtQuick
import Quickshell
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    tooltipApi: root.pluginApi

    // ===== REQUIRED PROPERTIES =====
    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)
    property ShellScreen screen
    property string widgetId: ""
    property string section: ""
    property int sectionWidgetIndex: -1
    property int sectionWidgetsCount: 0

    // ===== DATA BINDING =====
    readonly property var mainInstance: pluginApi?.mainInstance
    readonly property int mountedCount: mainInstance?.mountedCount ?? 0
    readonly property int totalDevices: mainInstance?.devices?.length ?? 0
    readonly property bool hasDevices: totalDevices > 0
    readonly property bool hasMountedDevices: mountedCount > 0

    readonly property bool showBadge:
        pluginApi?.pluginSettings?.showBadge ??
        pluginApi?.manifest?.metadata?.defaultSettings?.showBadge ??
        true

    readonly property bool hideWhenEmpty:
        pluginApi?.pluginSettings?.hideWhenEmpty ??
        pluginApi?.manifest?.metadata?.defaultSettings?.hideWhenEmpty ??
        false

    readonly property bool shouldShow: !hideWhenEmpty || hasDevices

    // ===== ICON COLOR =====
    property var cfg: pluginApi?.pluginSettings || ({})
    property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
    readonly property string iconColorKey: cfg.iconColor ?? defaults.iconColor ?? "none"
    readonly property color iconColor: root.theme.resolveColorKey(iconColorKey)

    // ===== VISIBILITY =====
    visible: shouldShow

    // ===== APPEARANCE =====
    icon: "usb"
    tooltipText: mainInstance?.buildTooltip()
    tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
    baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
    applyUiScale: false
    customRadius: root.theme.radiusL

    colorBg: hasMountedDevices ? root.theme.mPrimary : root.theme.capsuleColor
    colorFg: hasMountedDevices ? root.theme.mOnPrimary : root.iconColor !== "transparent" ? root.iconColor : root.theme.mOnSurface
    colorBgHover: root.theme.mHover
    colorFgHover: root.theme.mOnHover
    colorBorder: "transparent"
    colorBorderHover: "transparent"

    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    Rectangle {
        visible: hasMountedDevices && showBadge
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: root.theme.marginXXS
        anchors.rightMargin: root.theme.marginXXS
        width: badgeText.implicitWidth + root.theme.marginS
        height: badgeText.implicitHeight + root.theme.marginXS
        radius: height / 2
        color: root.theme.mPrimary
        z: 1

        NText {
            id: badgeText
            anchors.centerIn: parent
            text: mountedCount
            pointSize: root.theme.fontSizeXXS
            color: root.theme.mOnPrimary
            font.weight: Font.Bold
        }
    }

    // ===== INTERACTIONS =====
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

    // ===== CONTEXT MENU =====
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
