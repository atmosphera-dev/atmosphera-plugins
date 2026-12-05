import QtQuick
import Quickshell
import qs.Modules.Bar.Extras
import qs.Services.UI
Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    property ShellScreen screen
    property string widgetId: ""
    property string section: ""
    property int sectionWidgetIndex: -1
    property int sectionWidgetsCount: 0
    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)
    implicitWidth:  pill.width
    implicitHeight: pill.height
    readonly property bool _isRecording: (pluginApi?.mainInstance?.recordState ?? "") === "recording"
    BarPill {
        id: pill
        tooltipApi: root.pluginApi
        barLayout: root.layout
        screen: root.screen
        oppositeDirection: root.layout?.pillOppositeDirection ?? BarService.getPillDirection(root)
        forceClose: true
        icon:        "crosshair"
        tooltipText: pluginApi?.tr("widget.tooltip")
        onClicked: {
            if (!pluginApi) return
            if ((pluginApi.mainInstance?.recordState ?? "") === "recording")
                pluginApi.mainInstance?.runRecordStop()
            else
                pluginApi.togglePanel(root.screen, pill)
        }
        onRightClicked: {
            root.pluginApi?.showContextMenu(pill, [])
        }
    }
    Rectangle {
        visible: root._isRecording
        width: 8; height: 8; radius: root.theme.radiusXXS
        color: root.theme.mError
        anchors { top: pill.top; right: pill.right; topMargin: root.theme.marginXS; rightMargin: root.theme.marginXS }
        SequentialAnimation on opacity {
            running: root._isRecording; loops: Animation.Infinite
            NumberAnimation { to: 0.3; duration: 600 }
            NumberAnimation { to: 1.0; duration: 600 }
        }
    }
}
