import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Widgets
import qs.Services.UI
import qs.Services.System

Rectangle {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)

    property ShellScreen screen
    property string widgetId: ""
    property string section: ""

    implicitWidth: row.implicitWidth + root.theme.marginM * 2
    implicitHeight: root.layout?.barHeight ?? root.theme.barHeight

    color: root.theme.capsuleColor
    radius: root.theme.radiusM

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: root.theme.marginS

        AtmoIcon {
            icon: "letter-v"
            color: root.theme.mOnSurfaceVariant
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor

        onClicked: {
            if (pluginApi) {
                pluginApi.openPanel(root.screen, root);
            }
        }
    }
}
