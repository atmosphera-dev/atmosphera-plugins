pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import qs.Widgets

Item {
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

  implicitHeight: 44 * uiScale
  implicitWidth: seats.implicitWidth

  Rectangle {
    readonly property bool engaged: readButton.down || readButton.hovered || readButton.visualFocus
      || trash.hovered || trash.visualFocus
    objectName: "playgroundFileRowSurface:" + root.file
    anchors.fill: parent
    visible: engaged
    color: Qt.alpha(root.theme.mOnSurface, readButton.down ? 0.11 : engaged ? 0.05 : 0)
  }

  RowLayout {
    id: seats
    anchors.fill: parent
    spacing: 0

    Button {
      id: readButton
      objectName: "playgroundReadFile:" + root.file
      readonly property string fileDescription: root.description
      Layout.fillWidth: true
      Layout.fillHeight: true
      horizontalPadding: root.theme.marginL
      verticalPadding: 0
      text: root.file
      Accessible.description: root.description
      hoverEnabled: true
      focusPolicy: Qt.StrongFocus
      onClicked: root.readRequested()

      contentItem: RowLayout {
        spacing: root.theme.marginM

        Loader {
          Layout.alignment: Qt.AlignVCenter
          active: root.showFileIcon
          visible: active

          sourceComponent: AtmoIcon {
            icon: "file"
            applyUiScale: false
            pointSize: 16 * root.uiScale
            color: root.theme.mOnSurfaceVariant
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
            color: root.theme.mOnSurface
            font.family: "monospace"
            font.pixelSize: 13 * root.uiScale
          }

          Text {
            Layout.fillWidth: true
            visible: !!root.description
            text: root.description
            elide: Text.ElideRight
            color: root.theme.mOnSurfaceVariant
            font.pixelSize: 12 * root.uiScale
          }
        }
      }

      background: Rectangle {
        radius: root.theme.radiusXS
        color: "transparent"
        border.width: readButton.visualFocus ? root.theme.borderS : 0
        border.color: root.theme.mPrimary
      }
    }

    Item {
      Layout.preferredWidth: root.implicitHeight
      Layout.fillHeight: true

      EditorAction {
        id: trash
        objectName: "playgroundDeleteFile:" + root.file
        anchors.centerIn: parent
        width: height
        height: 32 * root.uiScale
        horizontalPadding: 0
        theme: root.theme
        iconName: "trash"
        ink: down ? root.theme.mError : root.theme.mOnSurfaceVariant
        Accessible.name: root.deleteLabel
        visible: root.canDelete
        onClicked: root.deleteRequested()
      }
    }
  }
}
