import QtQuick
import QtQuick.Layouts
import qs.Modules.DesktopWidgets
import qs.Widgets

DraggableDesktopWidget {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  property var pluginApi: null

  readonly property var cfg: pluginApi?.pluginSettings ?? ({})
  readonly property var defaults: pluginApi?.manifest?.metadata?.defaultSettings ?? ({})

  readonly property string message: widgetData.message ?? cfg.message ?? defaults.message ?? "Hello World"

  implicitWidth: 200
  implicitHeight: 120

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: root.theme.marginL
    spacing: root.theme.marginS

    AtmoIcon {
      icon: "noctalia"
      pointSize: root.theme.fontSizeXXL
      Layout.alignment: Qt.AlignHCenter
    }

    NText {
      text: root.message
      font.pointSize: root.theme.fontSizeM
      Layout.alignment: Qt.AlignHCenter
    }

    NText {
      text: "Desktop Widget"
      font.pointSize: root.theme.fontSizeS
      color: root.theme.mOnSurfaceVariant
      Layout.alignment: Qt.AlignHCenter
    }
  }
}
