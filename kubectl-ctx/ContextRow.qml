import QtQuick
import QtQuick.Layouts
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  property string contextName: ""
  property bool isActive: false
  property bool highlighted: false

  signal activated(string name)

  implicitHeight: Math.round(rowContent.implicitHeight + root.theme.marginS * 2)

  Rectangle {
    anchors.fill: parent
    radius: root.theme.radiusM
    color: {
      if (root.isActive) return Qt.alpha(root.theme.mPrimary, 0.15);
      if (root.highlighted) return Qt.alpha(root.theme.mPrimary, 0.08);
      if (hoverArea.containsMouse) return Qt.alpha(root.theme.mOnSurface, 0.06);
      return "transparent";
    }
  }

  RowLayout {
    id: rowContent
    anchors {
      left: parent.left
      right: parent.right
      verticalCenter: parent.verticalCenter
      leftMargin: root.theme.marginM
      rightMargin: root.theme.marginM
    }
    spacing: root.theme.marginS

    // Active indicator dot
    Rectangle {
      width: Math.round(root.theme.fontSizeS * 0.55)
      height: width
      radius: width / 2
      color: root.isActive ? root.theme.mPrimary : "transparent"
      border.width: root.isActive ? 0 : root.theme.borderS
      border.color: root.theme.mOnSurfaceVariant
      opacity: root.isActive ? 1.0 : 0.4
      Layout.alignment: Qt.AlignVCenter
    }

    NText {
      text: root.contextName
      pointSize: root.theme.fontSizeM
      font.weight: root.isActive ? Font.DemiBold : Font.Normal
      color: root.isActive ? root.theme.mPrimary : root.theme.mOnSurface
      elide: Text.ElideRight
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignVCenter
    }

    AtmoIcon {
      visible: root.isActive
      icon: "check"
      pointSize: root.theme.fontSizeM
      color: root.theme.mPrimary
      Layout.alignment: Qt.AlignVCenter
    }
  }

  MouseArea {
    id: hoverArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onPressed: {
      root.activated(root.contextName);
    }
  }
}
