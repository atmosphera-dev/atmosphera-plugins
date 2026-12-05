import QtQuick
import QtQuick.Layouts
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  property string resourceKind: ""
  property string resourceName: ""

  signal confirmed(string kind, string name)
  signal cancelled()

  implicitHeight: Math.round(confirmContent.implicitHeight + root.theme.marginL * 2)

  ColumnLayout {
    id: confirmContent
    anchors {
      left: parent.left
      right: parent.right
      verticalCenter: parent.verticalCenter
      margins: root.theme.marginL
    }
    spacing: root.theme.marginM

    AtmoIcon {
      icon: "alert-triangle"
      pointSize: root.theme.fontSizeXXL
      color: root.theme.mError
      Layout.alignment: Qt.AlignHCenter
    }

    NText {
      text: pluginApi?.tr("delete.title")
      pointSize: root.theme.fontSizeL
      font.weight: Font.DemiBold
      color: root.theme.mOnSurface
      Layout.alignment: Qt.AlignHCenter
    }

    NText {
      text: pluginApi?.tr("delete.confirm", { "resource": root.resourceKind + "/" + root.resourceName })
      pointSize: root.theme.fontSizeM
      color: root.theme.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignHCenter
      horizontalAlignment: Text.AlignHCenter
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: root.theme.marginM

      NButton {
        Layout.fillWidth: true
        text: pluginApi?.tr("delete.cancel")
        onClicked: root.cancelled()
      }

      NButton {
        Layout.fillWidth: true
        text: pluginApi?.tr("delete.yes")
        backgroundColor: root.theme.mError
        textColor: root.theme.mOnError
        onClicked: root.confirmed(root.resourceKind, root.resourceName)
      }
    }
  }
}
