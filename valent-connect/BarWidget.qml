import QtQuick
import Quickshell
import qs.Modules.Bar.Extras
import qs.Modules.Panels.Settings
import qs.Services.UI
import QtQuick.Layouts
import qs.Widgets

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

  readonly property string screenName: screen ? screen.name : ""

  readonly property var main: pluginApi?.mainInstance ?? null

  implicitWidth:  pill.width
  implicitHeight: pill.height

  visible: true

  RowLayout {
    id: layouts
    anchors.fill: parent
    spacing: root.theme.marginS

    BarPill {
      id: pill
      tooltipApi: root.pluginApi
      barLayout: root.layout
      Layout.alignment: Qt.AlignVCenter
      screen: root.screen
      oppositeDirection: root.layout?.pillOppositeDirection ?? BarService.getPillDirection(root)
      icon: root.main?.getConnectionStateIcon(root.main?.mainDevice ?? null, root.main?.daemonAvailable ?? false) ?? "exclamation-circle"
      autoHide: false
      text: {
        var m = root.main
        if (!m || !m.daemonAvailable || !m.mainDevice) return ""
        if (m.mainDevice.batteryCharge === -1) return ""
        return m.mainDevice.batteryCharge + "%"
      }
      tooltipText: pluginApi?.tr("bar.tooltip")
      onClicked: {
        if (pluginApi) {
          pluginApi.openPanel(root.screen, this)
        }
      }
    }
  }
}
