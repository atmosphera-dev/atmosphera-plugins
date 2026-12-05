import QtQuick
import qs.Widgets

Item {
  property var theme
  id: root

  property string iconPath: ""
  property string fallbackIcon: "sparkles"
  property color statusColor: root.theme.mOnSurface
  property real iconSize: root.theme.fontSizeXL
  property real dotSize: 8 * root.theme.uiScaleRatio

  // Through the shared image owner; a failure is labelled.
  NImageIcon {
    id: avatarImage
    anchors.fill: parent
    source: root.iconPath
    fillMode: Image.PreserveAspectFit
    smooth: true
    visible: status === Image.Ready || failed
  }

  AtmoIcon {
    anchors.centerIn: parent
    visible: avatarImage.status !== Image.Ready
    icon: root.fallbackIcon
    pointSize: root.iconSize
    applyUiScale: false
    color: root.statusColor
  }

  Rectangle {
    width: root.dotSize
    height: width
    radius: width / 2
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    color: root.statusColor
    border.width: root.theme.borderS
    border.color: root.theme.mSurface
  }
}