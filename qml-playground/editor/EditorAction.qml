import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import qs.Widgets

Button {
  id: root

  required property var theme
  property string iconName: ""
  property string iconLabel: ""
  property string tooltipText: iconLabel
  property bool emphasized: false
  property bool leading: false
  property bool compact: false
  property bool outlined: false
  property color ink: theme.mOnSurfaceVariant
  property color accent: theme.mPrimary
  property color accentInk: theme.mOnPrimary
  property color outline: theme.mOutline
  readonly property real uiScale: theme.uiScaleRatio

  implicitHeight: (compact ? 28 : 36) * uiScale
  implicitWidth: Math.max(implicitHeight, implicitContentWidth + leftPadding + rightPadding)
  horizontalPadding: iconLabel ? 0 : compact ? theme.marginM : emphasized ? theme.marginXL : theme.marginL
  verticalPadding: 0
  hoverEnabled: true
  // Tab and explicit return from a popup can focus the action; pointer
  // activation alone must not leave a keyboard ring.
  focusPolicy: Qt.TabFocus
  opacity: enabled ? 1 : 0.4
  Accessible.name: iconLabel || text
  ToolTip.text: tooltipText
  ToolTip.visible: !!tooltipText && hovered

  contentItem: Item {
    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight

    RowLayout {
      id: label
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: root.leading ? parent.left : undefined
      anchors.horizontalCenter: root.leading ? undefined : parent.horizontalCenter
      width: Math.min(implicitWidth, parent.width)
      spacing: root.theme.marginS

      AtmoIcon {
        visible: root.iconName !== ""
        applyUiScale: false
        icon: root.iconName
        pointSize: 16 * root.uiScale
        color: root.ink
      }

      Text {
        Layout.fillWidth: true
        visible: root.text !== ""
        text: root.text
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.emphasized ? root.accentInk : root.ink
        font.pixelSize: (root.compact ? 12 : 13) * root.uiScale
        font.weight: root.theme.fontWeightMedium
      }
    }
  }

  background: Rectangle {
    radius: root.theme.radiusXS
    readonly property bool focused: root.visualFocus && root.enabled && root.visible
    border.width: focused || root.outlined ? root.theme.borderS : 0
    border.color: focused ? (root.emphasized ? root.theme.mOnSurface : root.theme.mPrimary) : root.outline
    color: root.emphasized
      ? (root.down ? Qt.darker(root.accent, 1.18) : root.hovered ? Qt.lighter(root.accent, 1.12) : root.accent)
      : Qt.alpha(root.theme.mOnSurface, root.down ? 0.12 : root.hovered ? 0.06 : 0)
  }
}
