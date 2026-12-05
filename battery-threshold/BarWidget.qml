import QtQuick
import Quickshell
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

    readonly property var service: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

    readonly property real contentWidth: contentIcon.implicitWidth + root.theme.marginM * 2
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

        AtmoIcon {
            id: contentIcon
            anchors.centerIn: parent
            icon: "charging-pile"
            applyUiScale: false
            color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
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
                    pluginApi.showContextMenu(root, []);
                }
            }
        }
    }
}
