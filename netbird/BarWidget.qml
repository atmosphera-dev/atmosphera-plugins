import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets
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

    readonly property bool pillDirection: root.layout?.pillOppositeDirection ?? BarService.getPillDirection(root)

    readonly property var mainInstance: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext)

    readonly property bool barIsVertical: root.layout?.barIsVertical ?? (Settings.data.bar.position === "left" || Settings.data.bar.position === "right")

    readonly property real contentWidth: {
        if ((mainInstance?.compactMode ?? false) || !(mainInstance?.netbirdRunning ?? false)) {
            return (root.layout?.capsuleHeight ?? root.theme.capsuleHeight);
        }
        return contentRow.implicitWidth + root.theme.marginM * 2;
    }
    readonly property real contentHeight: root.layout?.capsuleHeight ?? root.theme.capsuleHeight

    implicitWidth: contentWidth
    implicitHeight: contentHeight

    Rectangle {
        id: visualCapsule
        x: root.theme.pixelAlignCenter(parent.width, width)
        y: root.theme.pixelAlignCenter(parent.height, height)
        width: root.contentWidth
        height: root.contentHeight
        color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
        radius: root.theme.radiusL

        RowLayout {
            id: contentRow
            anchors.centerIn: parent
            spacing: root.theme.marginS
            layoutDirection: Qt.LeftToRight

            NetBirdIcon {
                theme: root.theme
                pointSize: root.theme.fontSizeL
                applyUiScale: false
                crossed: !(mainInstance?.netbirdRunning ?? false)
                color: {
                    if (mainInstance?.netbirdRunning ?? false)
                        return root.theme.mPrimary;
                    return mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface;
                }
                opacity: (mainInstance?.isRefreshing ?? false) ? 0.5 : 1.0
            }

            ColumnLayout {
                visible: !(mainInstance?.compactMode ?? false) && (mainInstance?.netbirdRunning ?? false) && ((mainInstance?.showIpAddress ?? false) || (mainInstance?.showPeerCount ?? false))
                spacing: 2
                Layout.leftMargin: root.theme.marginXS
                Layout.rightMargin: root.theme.marginS

                NText {
                    visible: (mainInstance?.showIpAddress ?? false) && (mainInstance?.netbirdIp ?? false)
                    text: mainInstance?.netbirdIp || ""
                    pointSize: root.theme.fontSizeXS
                    color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
                    font.family: Settings.data.ui.fontFixed
                }
            }
        }
    }

    function openWidgetMenu() {
        root.pluginApi?.showContextMenu(root, () => [
            {
                "label": (mainInstance?.netbirdRunning ?? false) ? (pluginApi?.tr("context.disconnect") || "Disconnect") : (pluginApi?.tr("context.connect") || "Connect"),
                "id": "toggle-netbird",
                "icon": (mainInstance?.netbirdRunning ?? false) ? "plug-x" : "plug",
                "enabled": mainInstance?.netbirdInstalled ?? false
            }
        ], action => {
            if (action === "toggle-netbird") {
                if (mainInstance) {
                    mainInstance.toggleNetbird();
                }
            }
        });
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton) {
                if (pluginApi) {
                    pluginApi.openPanel(root.screen, root);
                }
            } else if (mouse.button === Qt.RightButton) {
                root.openWidgetMenu();
            }
        }
    }
}
