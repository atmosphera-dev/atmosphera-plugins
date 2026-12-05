import QtQuick
import QtQuick.Layouts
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

    readonly property bool pillDirection: root.layout?.pillOppositeDirection ?? BarService.getPillDirection(root)

    readonly property var mainInstance: pluginApi?.mainInstance

    readonly property real contentWidth: contentRow.implicitWidth + root.theme.marginM * 2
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

            AtmoIcon {
                icon: "server"
                pointSize: root.theme.fontSizeL
                color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
            }

            NText {
                text: pluginApi?.tr("widget.title")
                pointSize: root.theme.fontSizeS
                color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
                font.weight: root.theme.fontWeightMedium
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton

        onClicked: mouse => {
            if (pluginApi) {
                pluginApi.openPanel(root.screen, root);
            }
        }
    }
}
