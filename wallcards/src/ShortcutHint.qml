pragma ComponentBehavior: Bound

import QtQuick
import qs.Widgets

Row {
  property var theme
  id: hint

  required property string keys
  required property string label

  spacing: hint.theme.marginXS

  Row {
    anchors.verticalCenter: parent.verticalCenter
    spacing: hint.theme.marginXXS

    Repeater {
      model: hint.keys.split(" / ")

      Row {
        required property int index
        required property var modelData

        anchors.verticalCenter: parent.verticalCenter
        spacing: hint.theme.marginXXS

        // Separator between keys
        NText {
          anchors.verticalCenter: parent.verticalCenter
          color: Qt.alpha(hint.theme.mOnSurface, 0.3)
          font.pointSize: hint.theme.fontSizeXXS
          text: root.pluginApi?.tr("shortcuts.key-separator")
          visible: index > 0
        }

        // Keycap
        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          border.color: Qt.alpha(hint.theme.mOnSurface, 0.2)
          border.width: hint.theme.borderS
          color: Qt.alpha(hint.theme.mOnSurface, 0.08)
          height: hint.theme.marginL + 2
          radius: hint.theme.radiusXS
          width: Math.max(hint.theme.marginL + 2, keycapText.width + hint.theme.marginS)

          Rectangle {
            anchors.bottomMargin: 2
            anchors.fill: parent
            border.color: Qt.alpha(hint.theme.mOnSurface, 0.15)
            border.width: hint.theme.borderS
            color: Qt.alpha(hint.theme.mOnSurface, 0.05)
            radius: hint.theme.radiusXS

            NText {
              id: keycapText

              anchors.centerIn: parent
              color: Qt.alpha(hint.theme.mOnSurface, 0.6)
              font.bold: true
              font.pointSize: hint.theme.fontSizeXXS
              text: modelData.trim()
            }
          }
        }
      }
    }
  }

  NText {
    anchors.verticalCenter: parent.verticalCenter
    color: Qt.alpha(hint.theme.mOnSurface, 0.4)
    font.pointSize: hint.theme.fontSizeXXS
    text: hint.label
  }
}
