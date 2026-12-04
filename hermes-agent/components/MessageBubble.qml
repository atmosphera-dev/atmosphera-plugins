import QtQuick
import QtQuick.Layouts
import qs.Widgets

Rectangle {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  property var message: ({})

  readonly property string role: message.role || message.type || "assistant"
  readonly property string content: message.content || message.text || ""
  readonly property bool fromUser: role === "user"

  Layout.fillWidth: true
  radius: root.theme.radiusS
  color: fromUser ? root.theme.mPrimary : root.theme.mSurface
  implicitHeight: bubbleLayout.implicitHeight + root.theme.marginM * 2

  ColumnLayout {
    id: bubbleLayout
    anchors {
      left: parent.left
      right: parent.right
      top: parent.top
      margins: root.theme.marginM
    }
    spacing: root.theme.marginXS

    RowLayout {
      Layout.fillWidth: true
      spacing: root.theme.marginS

      AtmoIcon {
        icon: root.fromUser ? "user" : "sparkles"
        pointSize: root.theme.fontSizeM
        color: root.fromUser ? root.theme.mOnPrimary : root.theme.mPrimary
      }

      NText {
        text: root.fromUser ? (pluginApi?.tr("bubble.you")) : (pluginApi?.tr("bubble.hermes"))
        pointSize: root.theme.fontSizeS
        font.weight: root.theme.fontWeightSemiBold
        color: root.fromUser ? root.theme.mOnPrimary : root.theme.mOnSurface
        Layout.fillWidth: true
      }
    }

    NText {
      text: root.content
      pointSize: root.theme.fontSizeM
      color: root.fromUser ? root.theme.mOnPrimary : root.theme.mOnSurface
      wrapMode: Text.Wrap
      Layout.fillWidth: true
    }
  }
}
