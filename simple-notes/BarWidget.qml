import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

Item {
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

  readonly property real contentWidth: barIsVertical ? (root.layout?.capsuleHeight ?? Style.capsuleHeight) : contentRow.implicitWidth + Style.marginM * 2
  readonly property real contentHeight: root.layout?.capsuleHeight ?? Style.capsuleHeight

  implicitWidth: contentWidth
  implicitHeight: contentHeight

  Rectangle {
    id: visualCapsule
    x: Style.pixelAlignCenter(parent.width, width)
    y: Style.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    color: mouseArea.containsMouse ? AtmoColor.mHover : Style.capsuleColor
    radius: Style.radiusL

    RowLayout {
      id: contentRow
      anchors.centerIn: parent
      spacing: Style.marginS

      AtmoIcon {
        icon: "paperclip"
        applyUiScale: false
        color: mouseArea.containsMouse ? AtmoColor.mOnHover : AtmoColor.mOnSurface
      }

      NText {
        visible: !barIsVertical && root.showCount
        text: root.noteCount.toString()
        color: mouseArea.containsMouse ? AtmoColor.mOnHover : AtmoColor.mOnSurface
        font.pointSize: root.layout?.barFontSize ?? Style.barFontSize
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
