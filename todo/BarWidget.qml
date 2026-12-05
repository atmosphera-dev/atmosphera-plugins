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

  // Bar positioning properties
  readonly property string screenName: screen ? screen.name : ""
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real barHeight: root.layout?.barHeight ?? root.theme.getBarHeightForScreen(screenName)
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
  readonly property real barFontSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)

  readonly property real contentWidth: root.isVertical ? root.capsuleHeight : horizontalRow.implicitWidth + root.theme.marginM * 2
  readonly property real contentHeight: root.isVertical ? root.capsuleHeight : root.capsuleHeight

  readonly property int todoCount: getIntValue(pluginApi?.pluginSettings?.count, getIntValue(pluginApi?.manifest?.metadata?.defaultSettings?.count, 0))
  readonly property int completedCount: getIntValue(pluginApi?.pluginSettings?.completedCount, getIntValue(pluginApi?.manifest?.metadata?.defaultSettings?.completedCount, 0))
  readonly property int activeCount: todoCount - completedCount
  readonly property color contentColor: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface

  // Tooltip text for vertical mode
  readonly property string tooltipText: {
    var count = root.activeCount;
    var key = count === 1 ? "bar_widget.todo_count_singular" : "bar_widget.todo_count_plural";
    return pluginApi?.tr(key).replace("{count}", count);
  }

  implicitWidth: contentWidth
  implicitHeight: contentHeight

  function getIntValue(value, defaultValue) {
    return (typeof value === 'number') ? Math.floor(value) : defaultValue;
  }

  // Visual capsule - pixel-perfect centered
  Rectangle {
    id: visualCapsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    radius: root.theme.radiusL
    color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    Row {
      id: horizontalRow
      anchors.centerIn: parent
      spacing: root.theme.marginS
      visible: !root.isVertical

      AtmoIcon {
        anchors.verticalCenter: parent.verticalCenter
        icon: "clipboard-check"
        applyUiScale: false
        color: root.contentColor
      }

      NText {
        anchors.verticalCenter: parent.verticalCenter
        text: {
          var textKey = activeCount === 1 ? "bar_widget.todo_count_singular" : "bar_widget.todo_count_plural";
          var text = pluginApi?.tr(textKey);
          return text.replace("{count}", activeCount);
        }
        color: root.contentColor
        pointSize: root.barFontSize
        applyUiScale: false
      }
    }

    Column {
      id: verticalColumn
      anchors.centerIn: parent
      spacing: root.theme.marginS
      visible: root.isVertical

      AtmoIcon {
        anchors.horizontalCenter: parent.horizontalCenter
        icon: "clipboard-check"
        applyUiScale: false
        color: root.contentColor
      }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor

    onClicked: function (mouse) {
      if (mouse.button === Qt.LeftButton) {
        if (pluginApi) {
          Logger.i("Todo", "Opening Todo panel");
          pluginApi.openPanel(root.screen, this);
        }
      } else if (mouse.button === Qt.RightButton) {
        root.pluginApi?.showContextMenu(root, []);
      }
    }
    onEntered: {
      if (root.isVertical) {
        root.pluginApi?.showTooltip?.(root, tooltipText);
      }
    }
    onExited: {
      root.pluginApi?.hideTooltip?.(root);
    }
  }
}
