import QtQuick
import QtQuick.Layouts
import qs.Widgets

Rectangle {
  property var theme
  id: root

  default property alias content: contentArea.children
  property string headerIcon: "device-desktop"
  property color headerIconColor: root.theme.mPrimary
  property string outputName: ""
  property string disabledText: ""
  property bool isDisabled: false
  property real contentSpacing: root.theme.marginXS

  Layout.fillWidth: true
  implicitHeight: outerCol.implicitHeight + root.theme.marginM * 2
  color: root.theme.mSurfaceVariant
  radius: root.theme.radiusM

  data: [
    ColumnLayout {
      id: outerCol
      anchors {
        left: parent.left; right: parent.right
        verticalCenter: parent.verticalCenter
        margins: root.theme.marginM
      }
      spacing: root.theme.marginS

      RowLayout {
        spacing: root.theme.marginS
        AtmoIcon { icon: root.headerIcon; color: root.headerIconColor; pointSize: root.theme.fontSizeS }
        NText {
          text: root.outputName
          pointSize: root.theme.fontSizeM; font.weight: Font.Bold; color: root.theme.mOnSurface
        }
        NText {
          visible: root.isDisabled
          text: root.disabledText
          pointSize: root.theme.fontSizeXS; color: root.theme.mError
        }
      }

      ColumnLayout {
        id: contentArea
        Layout.fillWidth: true
        spacing: root.contentSpacing
      }
    }
  ]
}
