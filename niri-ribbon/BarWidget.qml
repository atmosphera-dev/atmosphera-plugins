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
    
    readonly property var mainInstance: pluginApi?.mainInstance
    readonly property real ratioStart: mainInstance?.ratioStart ?? 0
    readonly property real ratioWidth: mainInstance?.ratioWidth ?? 1

    implicitWidth: 160
    implicitHeight: root.layout?.capsuleHeight ?? root.theme.capsuleHeight

    Rectangle {
        id: track
        anchors.fill: parent
        anchors.margins: root.theme.marginS
        color: root.theme.mSurfaceVariant
        opacity: 0.3
        radius: root.theme.radiusS
        clip: true
        
        border.width: root.theme.borderS
        border.color: Qt.rgba(root.theme.mOnSurface.r, root.theme.mOnSurface.g, root.theme.mOnSurface.b, 0.1)

        Rectangle {
            id: viewportIndicator
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            
            width: Math.max(12, parent.width * Math.min(1.0, root.ratioWidth))
            x: Math.max(0, Math.min(parent.width - width, parent.width * root.ratioStart))
            
            color: root.theme.mPrimary
            radius: Math.max(0, root.theme.radiusS - root.theme.borderS)
            opacity: 0.8

            Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutQuint } }
            Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutQuint } }
            
            // Inner shine for a polished look
            Rectangle {
                anchors.fill: parent
                anchors.margins: root.theme.borderS
                color: "white"
                opacity: 0.15
                radius: Math.max(0, root.theme.radiusS - root.theme.borderS * 2)
            }
        }
    }
}
