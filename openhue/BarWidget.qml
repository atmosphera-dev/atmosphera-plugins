import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Widgets


Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  // Plugin API (injected by PluginService)
  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)

  // Required properties for bar widgets
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  readonly property real contentWidth: row.implicitWidth + root.theme.marginS * 2
  readonly property real contentHeight: root.layout?.barHeight ?? root.theme.barHeight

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
      id: row
      anchors.centerIn: parent
      spacing: root.theme.marginS

      AtmoIcon {
        icon: "lamp"
        color: root.theme.mPrimary
      }
    }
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
