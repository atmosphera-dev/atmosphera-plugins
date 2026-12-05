import QtQuick
import QtQuick.Layouts
import qs.Widgets

// Settings view for the NVIDIA Optimus plugin.
Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property bool settingsDirty: false

  implicitHeight: col.implicitHeight

  ColumnLayout {
    id: col
    anchors.left: parent.left
    anchors.right: parent.right
    spacing: root.theme.marginM

    NText {
      text: root.pluginApi?.tr("settings.title")
      font.weight: root.theme.fontWeightBold
      pointSize: root.theme.fontSizeL
      color: root.theme.mOnSurface
    }

    NText {
      Layout.fillWidth: true
      wrapMode: Text.WordWrap
      pointSize: root.theme.fontSizeS
      color: root.theme.mOnSurfaceVariant
      text: root.pluginApi?.tr("settings.description")
    }

    NText {
      Layout.fillWidth: true
      wrapMode: Text.WordWrap
      pointSize: root.theme.fontSizeXS
      color: root.theme.mOnSurfaceVariant
      text: root.pluginApi?.tr("settings.requirements")
    }
  }
}
