import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets
import qs.Services.UI
import qs.Services.System

Rectangle {
    id: root

    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)

    property ShellScreen screen
    property string widgetId: ""
    property string section: ""

    implicitWidth: row.implicitWidth + Style.marginM * 2
    implicitHeight: root.layout?.barHeight ?? Style.barHeight

    color: Style.capsuleColor
    radius: Style.radiusM

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: Style.marginS

        AtmoIcon {
            icon: "letter-v"
            color: AtmoColor.mOnSurfaceVariant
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
