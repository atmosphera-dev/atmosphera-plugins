import QtQuick
import qs.Widgets

Rectangle {
  property var theme
  id: root

  property string label: ""
  property bool active: false
  property real horizontalPadding: root.theme.marginM

  signal activated()

  property bool hovered: false

  width: text.implicitWidth + horizontalPadding * 2
  height: 28 * root.theme.uiScaleRatio
  radius: root.theme.radiusS
  color: active
    ? Qt.rgba(root.theme.mPrimary.r, root.theme.mPrimary.g, root.theme.mPrimary.b, 0.18)
    : hovered ? root.theme.mSurface : "transparent"
  border.color: active ? root.theme.mPrimary : root.theme.mOutline
  border.width: root.theme.borderS
  Behavior on color { ColorAnimation { duration: 100 } }

  NText {
    id: text
    anchors.centerIn: parent
    text: root.label
    pointSize: root.theme.fontSizeXS
    color: root.active ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
    font.weight: root.active ? 600 : 400
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    enabled: root.enabled
    onEntered: root.hovered = true
    onExited: root.hovered = false
    onClicked: root.activated()
  }
}
