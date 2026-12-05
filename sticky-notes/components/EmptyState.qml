import QtQuick
import QtQuick.Layouts
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: emptyState

  property var pluginApi: null

  ColumnLayout {
    anchors.centerIn: parent
    spacing: emptyState.theme.marginM

    AtmoIcon {
      Layout.alignment: Qt.AlignHCenter
      icon: "note"
      pointSize: emptyState.theme.fontSizeXXL * 2
      color: emptyState.theme.mOnSurfaceVariant
    }

    NText {
      Layout.alignment: Qt.AlignHCenter
      text: emptyState.pluginApi?.tr("notes.empty")
      font.pointSize: emptyState.theme.fontSizeM * emptyState.theme.uiScaleRatio
      color: emptyState.theme.mOnSurfaceVariant
    }

    NText {
      Layout.alignment: Qt.AlignHCenter
      text: emptyState.pluginApi?.tr("notes.create-first")
      font.pointSize: emptyState.theme.fontSizeS * emptyState.theme.uiScaleRatio
      color: emptyState.theme.mOutline
    }
  }
}
