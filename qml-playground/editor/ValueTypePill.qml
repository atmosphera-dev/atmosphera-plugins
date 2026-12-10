pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

ColumnLayout {
  id: root
  required property var theme
  required property font codeFont
  required property string typeName
  required property string note
  spacing: theme.marginXXS
  visible: typeName !== ""

  Rectangle {
    Layout.alignment: Qt.AlignRight
    implicitWidth: nameLabel.implicitWidth + 14 * root.theme.uiScaleRatio
    implicitHeight: nameLabel.implicitHeight + 2 * root.theme.uiScaleRatio
    color: root.theme.mSurface
    border.color: root.theme.mOutline
    border.width: root.theme.borderS
    radius: height / 2
    Text {
      id: nameLabel
      anchors.centerIn: parent
      text: root.typeName
      textFormat: Text.PlainText
      font.family: root.codeFont.family
      font.pointSize: root.theme.fontSizeXS
      color: root.theme.mOnSurface
    }
  }

  Text {
    visible: root.note !== ""
    Layout.alignment: Qt.AlignRight
    Layout.rightMargin: 7 * root.theme.uiScaleRatio
    text: root.note
    textFormat: Text.PlainText
    font.family: root.note === "JavaScript file" ? uiFont.font.family : root.codeFont.family
    font.pointSize: root.theme.fontSizeXXS
    color: root.theme.mOnSurfaceVariant
  }

  FontMetrics { id: uiFont }
}
