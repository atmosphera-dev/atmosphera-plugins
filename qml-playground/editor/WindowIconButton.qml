import QtQuick
import QtQuick.Controls.Basic
import qs.Widgets

Button {
  id: root

  required property var theme
  required property string label
  required property string iconName
  property bool rounded: false

  implicitWidth: implicitHeight
  implicitHeight: 32 * theme.uiScaleRatio
  padding: 0
  hoverEnabled: true
  Accessible.name: label

  background: Rectangle {
    radius: root.rounded ? height / 2 : root.theme.radiusXS
    border.width: root.rounded || root.visualFocus ? root.theme.borderS : 0
    border.color: root.visualFocus ? root.theme.mPrimary : root.theme.mOutline
    color: root.down || root.hovered ? root.theme.mHover : "transparent"
  }

  contentItem: Item {
    AtmoIcon {
      anchors.centerIn: parent
      applyUiScale: false
      icon: root.iconName
      pointSize: 16 * root.theme.uiScaleRatio
      color: root.down || root.hovered ? root.theme.mOnHover : root.theme.mOnSurface
    }
  }
}
