import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Widgets
import qs.Services.System

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    // Plugin API (injected by PluginService)
    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)
    property var cfg: pluginApi?.pluginSettings || ({})
    property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})

    // Required properties for bar widgets
    property ShellScreen screen
    property string widgetId: ""
    property string section: ""
    property int sectionWidgetIndex: -1
    property int sectionWidgetsCount: 0

    readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
    readonly property real contentWidth: row.implicitWidth + root.theme.marginM * 2
    readonly property real contentHeight: capsuleHeight

    readonly property color iconColor: root.theme.resolveColorKey(cfg.iconColor ?? defaults.iconColor ?? "none")

    implicitWidth: row.implicitWidth + root.theme.marginM * 2
    implicitHeight: root.layout?.barHeight ?? root.theme.barHeight

    Rectangle {
        id: visualCapsule
        x: root.theme.pixelAlignCenter(parent.width, width)
        y: root.theme.pixelAlignCenter(parent.height, height)
        width: root.contentWidth
        height: root.contentHeight
        color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
        radius: root.theme.radiusL
        border.color: root.theme.capsuleBorderColor
        border.width: root.theme.capsuleBorderWidth

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: root.theme.marginS

            AtmoIcon {
                icon: "burger"
                color: mouseArea.containsMouse ? root.theme.mOnHover : root.iconColor
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onClicked: {
            if (pluginApi) {
                pluginApi.openPanel(root.screen, root);
            }
        }

        onEntered: {
            root.pluginApi?.showTooltip?.(root, pluginApi?.tr("widget.tooltip"));
        }

        onExited: {
            root.pluginApi?.hideTooltip?.(root);
        }
    }
}
