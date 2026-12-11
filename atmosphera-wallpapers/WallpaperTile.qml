pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Widgets

Item {
  id: root

  required property var api
  required property var theme
  required property var picture
  required property string previewUnavailableLabel
  required property string favoriteLabel
  required property url thumbnailUrl
  required property bool selected
  required property bool busy
  required property bool favoriteOn

  signal apply
  signal toggleFavorite

  Rectangle {
    anchors.fill: parent
    anchors.margins: root.theme.marginXS
    color: pointer.hovered ? root.theme.mSurfaceVariant : root.theme.mSurface
    radius: root.theme.radiusM
    border.width: root.selected ? root.theme.borderM : root.theme.borderS
    border.color: root.selected ? root.theme.mPrimary : root.theme.mOutline

    Accessible.role: Accessible.Button
    Accessible.name: root.picture.title
    Accessible.description: root.picture.author + ", " + root.picture.license
    Accessible.onPressAction: if (!root.busy) root.apply()

    HoverHandler { id: pointer }
    MouseArea {
      anchors.fill: parent
      enabled: !root.busy
      cursorShape: Qt.PointingHandCursor
      onClicked: root.apply()
    }

    ColumnLayout {
      anchors.fill: parent
      anchors.margins: root.theme.marginS
      spacing: root.theme.marginXS

      Rectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true
        color: root.theme.mSurfaceVariant

        Image {
          id: thumbnail
          anchors.fill: parent
          asynchronous: true
          clip: true
          fillMode: Image.PreserveAspectCrop
          sourceSize.width: 480
          source: root.thumbnailUrl
        }

        NText {
          anchors.fill: parent
          anchors.margins: root.theme.marginS
          visible: thumbnail.status === Image.Error
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
          elide: Text.ElideRight
          text: root.previewUnavailableLabel
        }
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginXS

        ColumnLayout {
          Layout.fillWidth: true
          spacing: 0

          NText {
            Layout.fillWidth: true
            text: root.picture.title
            textFormat: Text.PlainText
            elide: Text.ElideRight
          }

          NText {
            Layout.fillWidth: true
            text: root.picture.author
            textFormat: Text.PlainText
            pointSize: root.theme.fontSizeS
            elide: Text.ElideRight
          }
        }

        AtmoIconButton {
          enabled: !root.busy
          baseSize: root.theme.baseWidgetSize * 0.75
          icon: root.favoriteOn ? "star-filled" : "star"
          colorBg: root.favoriteOn ? root.theme.mPrimary : root.theme.mSurfaceVariant
          colorFg: root.favoriteOn ? root.theme.mOnPrimary : root.theme.mOnSurface
          tooltipApi: root.api
          tooltipText: root.favoriteLabel
          Accessible.role: Accessible.Button
          Accessible.name: tooltipText
          Accessible.onPressAction: if (enabled) root.toggleFavorite()
          onClicked: root.toggleFavorite()
        }
      }
    }
  }
}
