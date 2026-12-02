import QtQuick
import Quickshell
import qs.Commons
import qs.Widgets
import qs.Services.UI

Item {
    id: root

    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)
    property ShellScreen screen
    property string widgetId: ""
    property string section: ""
    property int sectionWidgetIndex: -1
    property int sectionWidgetsCount: 0

    readonly property var service: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

    readonly property real contentWidth: contentIcon.implicitWidth + Style.marginM * 2
    readonly property real contentHeight: root.layout?.capsuleHeight ?? Style.capsuleHeight

    implicitWidth: contentWidth
    implicitHeight: contentHeight

    Rectangle {
        id: visualCapsule
        x: Style.pixelAlignCenter(parent.width, width)
        y: Style.pixelAlignCenter(parent.height, height)
        width: root.contentWidth
        height: root.contentHeight
        color: mouseArea.containsMouse ? AtmoColor.mHover : Style.capsuleColor
        radius: Style.radiusL

        AtmoIcon {
            id: contentIcon
            anchors.centerIn: parent
            icon: "charging-pile"
            applyUiScale: false
            color: mouseArea.containsMouse ? AtmoColor.mOnHover : AtmoColor.mOnSurface
        }
    }

    NPopupContextMenu {
        id: contextMenu

        model: [
            {
                "label": pluginApi?.tr("actions.widget-settings") || "Widget Settings",
                "action": "widget-settings",
                "icon": "settings"
            }
        ]

        onTriggered: action => {
            contextMenu.close();
            PanelService.closeContextMenu(screen);

            BarService.openPluginSettings(screen, pluginApi.manifest);
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onClicked: button => {
            if (pluginApi) {
                if (button.button === Qt.LeftButton) {
                    pluginApi.openPanel(root.screen);
                } else if (button.button === Qt.RightButton && root.service?.isAvailable) {
                    PanelService.showContextMenu(contextMenu, root, screen);
                }
            }
        }
    }
}
