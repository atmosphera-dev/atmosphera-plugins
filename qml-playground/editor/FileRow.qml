pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import qs.Widgets

RowLayout {
  id: root

  required property var theme
  required property string file
  required property string description
  required property bool canDelete
  required property bool showFileIcon
  required property string deleteLabel
  readonly property real uiScale: theme.uiScaleRatio
  signal readRequested()
  signal deleteRequested()

  spacing: 0

  Button {
    id: readButton
    objectName: "playgroundReadFile:" + root.file
    readonly property string fileDescription: root.description
    readonly property bool engaged: hovered || down
    Layout.fillWidth: true
    Layout.preferredHeight: 48 * root.uiScale
    padding: root.theme.marginL
    verticalPadding: root.theme.marginS
    text: root.file
    Accessible.description: root.description
    hoverEnabled: true
    onClicked: root.readRequested()

    contentItem: RowLayout {
      spacing: root.theme.marginM

      Loader {
        Layout.alignment: Qt.AlignVCenter
        active: root.showFileIcon
        visible: active

        sourceComponent: AtmoIcon {
          icon: "files"
          applyUiScale: false
          pointSize: 16 * root.uiScale
          color: readButton.engaged ? root.theme.mOnHover : root.theme.mOnSurfaceVariant
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: 0

        Text {
          Layout.fillWidth: true
          text: root.file
          textFormat: Text.PlainText
          elide: Text.ElideRight
          color: readButton.engaged ? root.theme.mOnHover : root.theme.mOnSurface
          font.family: "monospace"
          font.pixelSize: 13 * root.uiScale
        }

        Text {
          Layout.fillWidth: true
          visible: !!root.description
          text: root.description
          elide: Text.ElideRight
          color: readButton.engaged ? root.theme.mOnHover : root.theme.mOnSurfaceVariant
          font.pixelSize: 12 * root.uiScale
        }
      }
    }

    background: Rectangle {
      color: readButton.engaged ? root.theme.mHover : "transparent"
      border.width: readButton.visualFocus ? root.theme.borderS : 0
      border.color: root.theme.mPrimary
    }
  }

  Item {
    Layout.preferredWidth: trash.implicitWidth + 2 * root.theme.marginXS
    Layout.fillHeight: true

    WindowIconButton {
      id: trash
      objectName: "playgroundDeleteFile:" + root.file
      anchors.centerIn: parent
      theme: root.theme
      iconName: "trash"
      label: root.deleteLabel
      visible: root.canDelete
      onClicked: root.deleteRequested()
    }
  }
}
