import QtQuick
import QtQuick.Layouts
import qs.Widgets

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    property var pluginApi: null
    property var screen: null
    property string widgetId: ""
    property string section: ""
    property int sectionWidgetIndex: -1
    property int sectionWidgetsCount: 0

    // Ensures the widget occupies space in the bar
    implicitWidth: root.theme.baseWidgetSize
    implicitHeight: root.theme.baseWidgetSize
    
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight

    // Use AtmoIcon instead of AtmoIconButton to avoid circular background with inverted colors
    AtmoIcon {
        id: widgetIcon
        anchors.centerIn: parent
        icon: "layout-dashboard"
        // Default icon color: white/light gray, like the others. 
        // Add hover color if the mouse is over.
        color: mouseArea.containsMouse ? root.theme.mPrimary : root.theme.mOnSurface
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        
        onClicked: {
            if (pluginApi) {
                pluginApi.openPanel(root.screen, root)
            }
        }
    }
}
