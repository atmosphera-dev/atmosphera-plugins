pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "Documents.js" as Documents

Item {
  id: root

  required property var theme
  required property var tr
  required property bool hasWorkspacePlugins
  required property var tabs
  required property int openedIndex
  readonly property var document: tabs[openedIndex] ?? null
  readonly property real uiScale: theme.uiScaleRatio
  signal tabRequested(string key, string file)

  objectName: "playgroundEditorPane"

  ColumnLayout {
    visible: !root.document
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

  ColumnLayout {
    anchors.fill: parent
    visible: !!root.document
    spacing: 0

    ListView {
      id: tabsView

      objectName: "playgroundSourceTabs"
      Layout.fillWidth: true
      Layout.preferredHeight: 44 * root.uiScale
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      orientation: ListView.Horizontal
      leftMargin: root.theme.marginS
      rightMargin: root.theme.marginS
      model: root.tabs.length
      currentIndex: root.openedIndex
      onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

      delegate: Button {
        id: tabButton

        required property int index
        readonly property var row: root.tabs[index]
        readonly property bool selected: root.openedIndex === index
        readonly property bool engaged: hovered || down

        objectName: "playgroundSourceTab"
        height: tabsView.height
        width: Math.min(implicitWidth, tabsView.width - 2 * root.theme.marginS)
        padding: root.theme.marginL
        text: row ? Documents.label(root.tabs, row) : ""
        hoverEnabled: true
        Accessible.role: Accessible.PageTab
        Accessible.selected: selected
        onClicked: if (row) root.tabRequested(row.key, row.file)

        contentItem: Text {
          text: tabButton.text
          verticalAlignment: Text.AlignVCenter
          elide: Text.ElideRight
          color: tabButton.engaged ? root.theme.mOnHover : root.theme.mOnSurface
          font.pixelSize: 13 * root.uiScale
          font.weight: tabButton.selected ? root.theme.fontWeightSemiBold : root.theme.fontWeightMedium
        }

        background: Rectangle {
          color: tabButton.engaged ? root.theme.mHover : "transparent"
          border.color: root.theme.mPrimary
          border.width: tabButton.visualFocus ? root.theme.borderS : 0

          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 2 * root.theme.borderS
            visible: tabButton.selected
            color: root.theme.mPrimary
          }
        }
      }
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: root.theme.borderS
      color: root.theme.mOutline
    }

    Item {
      Layout.fillWidth: true
      Layout.fillHeight: true

      CodeEditor {
        anchors.fill: parent
        theme: root.theme
        visible: root.document?.text !== undefined
        sourceText: root.document?.text ?? ""
      }

      Text {
        anchors.centerIn: parent
        width: Math.max(0, parent.width - 2 * root.theme.marginL)
        visible: !!root.document && root.document.text === undefined
        text: root.tr(root.document?.failed ? "editor.source-unavailable" : "editor.source-loading")
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        color: root.theme.mOnSurfaceVariant
        font.pixelSize: 15 * root.uiScale
      }
    }
  }
}
