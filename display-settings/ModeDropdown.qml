pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var output
  property var pluginApi
  property bool expanded: false

  signal modeSelected(string modeLabel)

  spacing: root.theme.marginXS

  readonly property string currentModeText: {
    var idx = output.currentModeIndex
    var modes = output.modes || []
    if (idx >= 0 && idx < modes.length) {
      var m = modes[idx]
      return m.width + "x" + m.height + " @ " + parseFloat(m.refreshRate).toFixed(1) + " Hz"
    }
    return "-"
  }

  Rectangle {
    id: header
    property bool hovered: false
    Layout.fillWidth: true
    height: 34 * root.theme.uiScaleRatio
    radius: root.theme.radiusS
    color: hovered ? root.theme.mSurface : "transparent"
    border.color: root.theme.mOutline
    border.width: root.theme.borderS

    RowLayout {
      anchors { fill: parent; leftMargin: root.theme.marginS; rightMargin: root.theme.marginS }
      spacing: root.theme.marginS

      NText {
        text: root.pluginApi?.tr("panel.mode")
        pointSize: root.theme.fontSizeS; font.weight: Font.DemiBold; color: root.theme.mOnSurfaceVariant
      }
      NText {
        text: root.currentModeText
        pointSize: root.theme.fontSizeS; color: root.theme.mOnSurface
        Layout.fillWidth: true
        elide: Text.ElideRight
      }
      AtmoIcon {
        icon: root.expanded ? "chevron-up" : "chevron-down"
        pointSize: root.theme.fontSizeXS; color: root.theme.mOnSurfaceVariant
      }
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: header.hovered = true
      onExited: header.hovered = false
      onClicked: root.expanded = !root.expanded
    }
  }

  ColumnLayout {
    visible: root.expanded
    Layout.fillWidth: true
    spacing: 0

    Repeater {
      model: root.output.modes || []

      delegate: Rectangle {
        required property int index
        required property var modelData
        id: row
        property var mode: modelData
        property bool isCurrent: index === root.output.currentModeIndex
        property bool hovered: false

        Layout.fillWidth: true
        height: 34 * root.theme.uiScaleRatio
        radius: root.theme.radiusS
        color: isCurrent
          ? Qt.rgba(root.theme.mPrimary.r, root.theme.mPrimary.g, root.theme.mPrimary.b, 0.18)
          : hovered ? root.theme.mSurface : "transparent"
        Behavior on color { ColorAnimation { duration: 100 } }

        RowLayout {
          anchors { fill: parent; leftMargin: root.theme.marginM; rightMargin: root.theme.marginS }
          spacing: root.theme.marginS

          NText {
            text: row.mode.width + "x" + row.mode.height
            pointSize: root.theme.fontSizeS
            color: row.isCurrent ? root.theme.mPrimary : root.theme.mOnSurface
            font.weight: row.isCurrent ? 600 : 400
          }
          NText {
            text: root.pluginApi?.tr("panel.refreshRateSuffix").arg(parseFloat(row.mode.refreshRate).toFixed(1))
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurfaceVariant
          }
          NText {
            visible: row.mode.isPreferred
            text: root.pluginApi?.tr("panel.preferred")
            pointSize: root.theme.fontSizeXS
            color: root.theme.mPrimary
          }
          Item { Layout.fillWidth: true }
          AtmoIcon {
            icon: "check"
            color: root.theme.mPrimary
            pointSize: root.theme.fontSizeS
            visible: row.isCurrent
          }
        }

        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          enabled: root.enabled
          onEntered: row.hovered = true
          onExited: row.hovered = false
          onClicked: {
            if (!row.isCurrent) {
              root.modeSelected(row.mode.label)
              root.expanded = false
            }
          }
        }
      }
    }
  }
}
