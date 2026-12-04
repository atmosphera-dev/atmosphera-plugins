import QtQuick
import QtQuick.Layouts

Rectangle {
  id: root

  required property var theme
  readonly property real uiScale: theme.uiScaleRatio
  readonly property real horizontalBarSize: 31 * uiScale
  readonly property real verticalBarSize: 33 * uiScale

  objectName: "playgroundWorkspace"
  color: theme.mSurfaceVariant

  Rectangle {
    anchors.fill: parent
    anchors.margins: root.theme.margin2S
    radius: root.theme.radiusL
    color: root.theme.mSurface
    border.color: root.theme.mOutline
    border.width: root.theme.borderS

    GridLayout {
      anchors.fill: parent
      columns: 3
      rowSpacing: 0
      columnSpacing: 0

      Item {
        objectName: "playgroundTopBar"
        Layout.columnSpan: 3
        Layout.fillWidth: true
        Layout.preferredHeight: root.horizontalBarSize
      }

      Item {
        objectName: "playgroundLeftBar"
        Layout.fillHeight: true
        Layout.preferredWidth: root.verticalBarSize
      }

      Rectangle {
        objectName: "playgroundCanvas"
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: root.theme.radiusM
        gradient: Gradient {
          GradientStop { position: 0; color: Qt.tint(root.theme.mSurface, Qt.alpha(root.theme.mPrimary, 0.15)) }
          GradientStop { position: 1; color: Qt.darker(root.theme.mSurface, 1.4) }
        }
      }

      Item {
        objectName: "playgroundRightBar"
        Layout.fillHeight: true
        Layout.preferredWidth: root.verticalBarSize
      }

      Item {
        objectName: "playgroundBottomBar"
        Layout.columnSpan: 3
        Layout.fillWidth: true
        Layout.preferredHeight: root.horizontalBarSize
      }
    }
  }
}
