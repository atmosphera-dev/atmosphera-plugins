pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import qs.Widgets

Button {
  id: root

  required property var theme
  required property string label
  required property string removeLabel
  readonly property real uiScale: theme.uiScaleRatio
  signal removed

  objectName: "playgroundPill"
  implicitHeight: 32 * uiScale
  padding: 0
  leftPadding: theme.marginL
  rightPadding: theme.marginL
  hoverEnabled: true
  Accessible.name: removeLabel
  onClicked: removed()

  background: Rectangle {
    radius: height / 2
    color: root.down || root.hovered ? root.theme.mHover : root.theme.mPrimary
    border.color: root.theme.mOnPrimary
    border.width: root.visualFocus ? root.theme.borderS : 0
  }

  contentItem: Item {
    implicitWidth: content.implicitWidth
    implicitHeight: content.implicitHeight

    RowLayout {
      id: content
      anchors.centerIn: parent
      spacing: root.theme.marginL

      Text {
        objectName: "playgroundPillLabel"
        Layout.alignment: Qt.AlignVCenter
        Layout.maximumWidth: 220 * root.uiScale
        text: root.label
        elide: Text.ElideRight
        font.pixelSize: 13 * root.uiScale
        font.weight: root.theme.fontWeightMedium
        color: root.down || root.hovered ? root.theme.mOnHover : root.theme.mOnPrimary
      }

      Loader {
        Layout.alignment: Qt.AlignVCenter
        active: root.hovered || root.visualFocus || root.down
        visible: active

        sourceComponent: AtmoIcon {
          objectName: "playgroundPillRemoveIcon"
          icon: "x"
          pointSize: 16 * root.uiScale
          applyUiScale: false
          color: root.down || root.hovered ? root.theme.mOnHover : root.theme.mOnPrimary
        }
      }
    }
  }
}
