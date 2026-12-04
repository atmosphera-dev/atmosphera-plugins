import QtQuick
import QtQuick.Layouts
import qs.Widgets

Rectangle {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  property var approval: ({})
  signal approve(bool all)
  signal deny()

  readonly property bool pending: approval.pending || false
  readonly property string toolName: approval.tool_name || approval.tool || ""
  readonly property string message: approval.message || approval.reason || ""

  Layout.fillWidth: true
  visible: pending
  radius: root.theme.radiusS
  color: Qt.rgba(0.96, 0.62, 0.04, 0.14)
  border.color: "#f59e0b"
  border.width: root.theme.borderS
  implicitHeight: approvalLayout.implicitHeight + root.theme.marginL * 2

  ColumnLayout {
    id: approvalLayout
    anchors {
      left: parent.left
      right: parent.right
      top: parent.top
      margins: root.theme.marginL
    }
    spacing: root.theme.marginM

    RowLayout {
      Layout.fillWidth: true
      spacing: root.theme.marginM

      AtmoIcon {
        icon: "shield-question"
        pointSize: root.theme.fontSizeXL
        color: "#f59e0b"
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginXXS

        NText {
          text: toolName !== "" ? toolName : pluginApi?.tr("panel.approvalRequired")
          pointSize: root.theme.fontSizeM
          font.weight: root.theme.fontWeightSemiBold
          color: root.theme.mOnSurface
          Layout.fillWidth: true
          elide: Text.ElideRight
        }

        NText {
          visible: message !== ""
          text: message
          pointSize: root.theme.fontSizeS
          color: root.theme.mOnSurfaceVariant
          wrapMode: Text.Wrap
          Layout.fillWidth: true
        }
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: root.theme.marginS

      Item { Layout.fillWidth: true }

      NButton {
        text: pluginApi?.tr("panel.deny")
        icon: "x"
        onClicked: root.deny()
      }

      NButton {
        text: pluginApi?.tr("panel.approve")
        icon: "check"
        onClicked: root.approve(false)
      }

      NButton {
        text: pluginApi?.tr("panel.approveSession")
        icon: "checks"
        onClicked: root.approve(true)
      }
    }
  }
}
