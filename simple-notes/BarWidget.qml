import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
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

  readonly property string barPosition: (root.layout?.barPosition ?? Settings.data.bar.position) || "top"
  readonly property bool barIsVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")

  // Settings
  readonly property bool showCount: pluginApi?.pluginSettings?.showCountInBar ?? true

  function getIntValue(value, defaultValue) {
    return (typeof value === 'number') ? Math.floor(value) : defaultValue;
  }

  readonly property int noteCount: getIntValue(pluginApi?.pluginSettings?.count, 0)

  readonly property real contentWidth: barIsVertical ? (root.layout?.capsuleHeight ?? root.theme.capsuleHeight) : contentRow.implicitWidth + root.theme.marginM * 2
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

      AtmoIcon {
        icon: "paperclip"
        applyUiScale: false
        color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
      }

      NText {
        visible: !barIsVertical && root.showCount
        text: root.noteCount.toString()
        color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
        font.pointSize: root.layout?.barFontSize ?? root.theme.barFontSize
        font.weight: Font.Medium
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
        pluginApi.openPanel(root.screen);
      }
    }
  }
}
