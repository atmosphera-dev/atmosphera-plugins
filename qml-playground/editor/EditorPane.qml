import QtQuick
import QtQuick.Layouts

Item {
  id: root

  required property var theme
  required property var tr
  required property bool hasWorkspacePlugins
  readonly property real uiScale: theme.uiScaleRatio

  objectName: "playgroundEditorPane"

  ColumnLayout {
    anchors.centerIn: parent
    width: Math.min(parent.width - 2 * root.theme.margin2S, 460 * root.uiScale)
    spacing: root.theme.marginXL

    Image {
      Layout.alignment: Qt.AlignHCenter
      Layout.preferredWidth: Math.min(300 * root.uiScale, parent.width)
      Layout.preferredHeight: 200 * root.uiScale
      fillMode: Image.PreserveAspectFit
      source: Qt.resolvedUrl("workspace-guide.svg")
    }

    Text {
      Layout.fillWidth: true
      text: root.tr("editor.hero-title")
      horizontalAlignment: Text.AlignHCenter
      elide: Text.ElideRight
      color: root.theme.mOnSurface
      font.pixelSize: 24 * root.uiScale
      font.weight: root.theme.fontWeightSemiBold
    }

    Text {
      Layout.fillWidth: true
      objectName: "playgroundHeroSubtitle"
      text: root.tr(root.hasWorkspacePlugins ? "editor.hero-pick" : "editor.hero-empty")
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
      color: root.theme.mOnSurfaceVariant
      font.pixelSize: 15 * root.uiScale
    }
  }
}
