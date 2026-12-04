import QtQuick
import qs.Widgets

Rectangle {
  property var theme
  id: root
  property string label: ""
  property color bg: "#888888"
  property color fg: "#FFFFFF"
  width: badgeText.implicitWidth + root.theme.marginM * 2
  height: badgeText.implicitHeight + root.theme.marginS * 2
  radius: root.theme.radiusS
  color: bg
  border.color: Qt.darker(bg, 1.4)
  border.width: Math.max(1, root.theme.borderS)

  NText {
    id: badgeText
    anchors.centerIn: parent
    text: root.label
    color: root.fg
    pointSize: root.theme.fontSizeM
    font.weight: root.theme.fontWeightBold
  }
}
