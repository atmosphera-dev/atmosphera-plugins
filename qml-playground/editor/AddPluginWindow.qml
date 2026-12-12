pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import qs.Widgets

FloatingWindow {
  id: root

  required property var theme
  required property var tr
  readonly property real scale: theme.uiScaleRatio
  property var _choices: []
  property bool _focusSearchOnActivation: false
  signal pluginAdded(var plugin)

  title: tr("editor.picker")
  visible: false
  implicitWidth: 680 * scale
  implicitHeight: 540 * scale
  color: theme.mSurface
  onVisibleChanged: {
    if (!visible)
      releaseRows();
  }
  Component.onDestruction: releaseRows()

  function open(installed, workspace) {
    const present = new Set(workspace.map(row => row.pluginId));
    _choices = installed.filter(row => !present.has(row.pluginId));
    search.text = "";
    _focusSearchOnActivation = true;
    visible = true;
    contentItem.Window.window?.requestActivate();
    focusSearchWhenActive();
  }

  function closePicker() {
    releaseRows();
    visible = false;
  }

  function releaseRows() {
    _focusSearchOnActivation = false;
    _choices = [];
  }

  function focusSearchWhenActive() {
    if (!_focusSearchOnActivation || !visible || !contentItem.Window.window?.active)
      return;
    _focusSearchOnActivation = false;
    search.inputItem.forceActiveFocus();
  }

  Connections {
    target: root.contentItem.Window.window
    function onActiveChanged() { root.focusSearchWhenActive(); }
  }

  function searchPlugins(choices, query) {
    const term = query.trim().toLocaleLowerCase();
    return choices.filter(row => row.name.toLocaleLowerCase().includes(term));
  }

  function choose(plugin) {
    pluginAdded(plugin);
    closePicker();
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: root.theme.margin2S
    spacing: root.theme.marginL

    RowLayout {
      Layout.fillWidth: true

      Text {
        Layout.fillWidth: true
        text: root.title
        color: root.theme.mOnSurface
        elide: Text.ElideRight
        font.pixelSize: root.theme.fontSizeXL
        font.weight: root.theme.fontWeightSemiBold
      }

      WindowIconButton {
        theme: root.theme
        label: root.tr("editor.close")
        iconName: "x"
        onClicked: root.closePicker()
      }
    }

    NTextInput {
      id: search
      objectName: "playgroundSearch"
      Layout.fillWidth: true
      placeholderText: root.tr("editor.search")
      inputIconName: "search"
    }

    ListView {
      id: results
      objectName: "playgroundResults"
      Layout.fillWidth: true
      Layout.fillHeight: true
      clip: true
      spacing: root.theme.marginS
      model: root.searchPlugins(root._choices, search.text)
      ScrollBar.vertical: ScrollBar {}

      delegate: Rectangle {
        id: tile
        required property var modelData

        width: ListView.view.width
        height: implicitHeight
        implicitHeight: row.implicitHeight + 2 * root.theme.marginM
        radius: root.theme.radiusS
        color: root.theme.mSurfaceVariant

        function previewSource(plugin) {
          const directory = plugin.previewDirectory;
          if (!directory || previewFiles.status !== FolderListModel.Ready || previewFiles.count !== 1)
            return "";
          // A recycled delegate can still have rows from its previous folder.
          return previewFiles.get(0, "filePath") === directory + "/preview.png"
            ? previewFiles.folder.toString() + "/preview.png" : "";
        }

        FolderListModel {
          id: previewFiles
          folder: tile.modelData.previewDirectory
            ? "file://" + tile.modelData.previewDirectory.split("/").map(part => encodeURIComponent(part)).join("/") : ""
          nameFilters: ["preview.png"]
          showDirs: false
          showOnlyReadable: true
        }

        RowLayout {
          id: row
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginL

          Item {
            Layout.preferredWidth: 112 * root.scale
            Layout.preferredHeight: 64 * root.scale

            AtmoIcon {
              anchors.centerIn: parent
              icon: "apps"
              color: root.theme.mOnSurfaceVariant
              visible: preview.status !== Image.Ready
            }

            Image {
              id: preview
              objectName: "playgroundInstalledPreview"
              anchors.fill: parent
              source: tile.previewSource(tile.modelData)
              fillMode: Image.PreserveAspectFit
              asynchronous: true
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginXS

            Text {
              objectName: "playgroundResultName"
              Layout.fillWidth: true
              text: tile.modelData.name
              elide: Text.ElideRight
              color: root.theme.mOnSurface
              font.pixelSize: root.theme.fontSizeM
              font.weight: root.theme.fontWeightSemiBold
            }

            Text {
              objectName: "playgroundResultStatus"
              Layout.fillWidth: true
              text: [tile.modelData.example ? root.tr("editor.example") : "",
                     tile.modelData.enabled ? "" : root.tr("editor.disabled")].filter(Boolean).join(" / ")
              visible: text !== ""
              elide: Text.ElideRight
              color: root.theme.mOnSurfaceVariant
              font.pixelSize: root.theme.fontSizeS
            }
          }

          NButton {
            objectName: "playgroundChoose"
            text: root.tr("editor.add")
            keyboardAccessible: true
            onClicked: root.choose(tile.modelData)
          }
        }
      }
    }

    Text {
      Layout.fillWidth: true
      visible: results.count === 0
      text: search.text.trim() ? root.tr("editor.no-match") : root.tr("editor.no-installed")
      color: root.theme.mOnSurface
      elide: Text.ElideRight
      font.pixelSize: root.theme.fontSizeM
    }
  }
}
