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
  required property bool current
  required property bool waitingUpdate
  required property string waitingLabel
  property string leadingIcon: ""
  property string pathTooltip: ""
  readonly property real uiScale: theme.uiScaleRatio
  readonly property real seatPadding: theme.marginL + theme.borderS
  readonly property real glyphSize: 16 * uiScale
  readonly property bool showRemove: hovered || visualFocus || down
  readonly property color foreground: down ? theme.mOnHover : current ? theme.mOnPrimary : theme.mOnSurface
  signal removed

  objectName: "playgroundPill"
  implicitHeight: 32 * uiScale
  padding: 0
  leftPadding: seatPadding
  rightPadding: showRemove ? 0 : seatPadding
  hoverEnabled: true
  Accessible.name: removeLabel
  Accessible.description: waitingUpdate ? waitingLabel : ""
  ToolTip.text: pathTooltip
  ToolTip.visible: pathTooltip !== "" && (hovered || visualFocus)
  onClicked: removed()

  background: Rectangle {
    radius: height / 2
    color: root.down ? root.theme.mHover : root.current ? root.theme.mPrimary : root.theme.mSurfaceVariant
    border.color: root.visualFocus ? root.foreground : root.current ? root.theme.mPrimary : root.theme.mOutline
    border.width: root.visualFocus ? 2 * root.theme.borderS : root.theme.borderS
  }

  contentItem: RowLayout {
    spacing: 0

    Rectangle {
      objectName: "playgroundPillWaiting"
      visible: root.waitingUpdate
      Layout.rightMargin: root.theme.marginS
      Layout.alignment: Qt.AlignVCenter
      implicitWidth: 6 * root.uiScale
      implicitHeight: implicitWidth
      radius: width / 2
      color: root.theme.mStandout
    }

    Item {
      Layout.fillHeight: true
      Layout.rightMargin: root.theme.marginS
      visible: root.leadingIcon !== ""
      implicitWidth: leading.implicitWidth

      AtmoIcon {
        id: leading
        objectName: "playgroundPillLeadingIcon"
        anchors.centerIn: parent
        icon: root.leadingIcon
        pointSize: root.glyphSize
        applyUiScale: false
        color: root.foreground
      }
    }

    Text {
      objectName: "playgroundPillLabel"
      Layout.alignment: Qt.AlignVCenter
      Layout.maximumWidth: 220 * root.uiScale
      text: root.label
      textFormat: Text.PlainText
      elide: Text.ElideRight
      font.pixelSize: 13 * root.uiScale
      font.weight: root.current ? root.theme.fontWeightMedium : Font.Normal
      color: root.foreground
    }

    Item {
      objectName: "playgroundPillRemoveSlot"
      Layout.fillHeight: true
      implicitWidth: removeIcon.implicitWidth + 2 * root.seatPadding
      visible: root.showRemove

      AtmoIcon {
        id: removeIcon
        objectName: "playgroundPillRemoveIcon"
        anchors.centerIn: parent
        icon: "x"
        pointSize: root.glyphSize
        applyUiScale: false
        color: root.foreground
      }
    }
  }
}
