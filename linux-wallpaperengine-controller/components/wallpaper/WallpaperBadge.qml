import QtQuick
import QtQuick.Layouts

import qs.Widgets

Rectangle {
  property var theme
  id: root

  property string badgeIcon: ""
  property string badgeText: ""
  property color badgeColor: root.theme.mOnSurfaceVariant
  property color badgeBgColor: Qt.alpha(root.theme.mSurfaceVariant, 0.24)
  property bool compact: false

  color: badgeBgColor
  radius: compact ? root.theme.radiusXS : root.theme.radiusS
  implicitWidth: compact ? badgeIconItem.implicitWidth + root.theme.marginXS * 2 : badgeRow.implicitWidth + root.theme.marginS * 2
  implicitHeight: compact ? badgeIconItem.implicitHeight + root.theme.marginXS * 2 : badgeRow.implicitHeight + root.theme.marginXS * 2

  RowLayout {
    id: badgeRow
    anchors.centerIn: parent
    spacing: root.theme.marginXS
    visible: !root.compact

    AtmoIcon {
      icon: root.badgeIcon
      pointSize: root.theme.fontSizeM
      color: root.badgeColor
    }

    NText {
      text: root.badgeText
      color: root.badgeColor
      font.pointSize: root.theme.fontSizeXS
      font.weight: Font.Medium
      elide: Text.ElideRight
      visible: root.badgeText.length > 0
    }
  }

  AtmoIcon {
    id: badgeIconItem
    anchors.centerIn: parent
    visible: root.compact
    icon: root.badgeIcon
    pointSize: root.theme.fontSizeM
    color: root.badgeColor
  }
}
