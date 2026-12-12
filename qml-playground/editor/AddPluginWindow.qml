pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs as Dialogs
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import qs.Widgets
import "PickerItems.js" as PickerItems

FloatingWindow {
  id: root

  required property var theme
  required property var tr
  readonly property real scale: theme.uiScaleRatio
  property var requestOpenFile: null
  property var knownFiles: []
  property var _choices: []
  property var _files: []
  readonly property var _matchedFiles: PickerItems.search(_files, search.text)
  property var _fileOffer: null
  property var _fileRequest: null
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
    const presentFiles = new Set(workspace.filter(row => row.kind === "file").map(row => row.key));
    _files = knownFiles.filter(row => !presentFiles.has(row.key));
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
    _files = [];
    _fileOffer = null;
    _fileRequest = null;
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

  function choose(plugin) {
    pluginAdded(plugin);
    closePicker();
  }

  function chooseFile(item) {
    if (!item || !requestOpenFile || _fileRequest)
      return;
    _fileOffer = null;
    const request = {item};
    _fileRequest = request;
    requestOpenFile(item).then(result => root.finishFileChoice(request, result));
  }

  function finishFileChoice(request, result) {
    if (_fileRequest !== request)
      return;
    _fileRequest = null;
    if (result.ok && !result.value?.offer)
      closePicker();
    else
      _fileOffer = {item: request.item, offer: result.value?.offer, error: !result.ok};
  }

  Dialogs.FileDialog {
    id: fileDialog
    title: root.tr("editor.open-qml")
    fileMode: Dialogs.FileDialog.OpenFile
    nameFilters: [root.tr("editor.qml-file-filter")]
    onAccepted: root.chooseFile(PickerItems.dialogFile(selectedFile))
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
      model: PickerItems.search(root._choices, search.text)
      ScrollBar.vertical: ScrollBar {}

      header: ColumnLayout {
        width: results.width
        spacing: root.theme.marginS

        PickerRow {
          Layout.fillWidth: true
          visible: !!root.requestOpenFile
          name: root.tr("editor.open-qml")
          description: root._fileOffer?.error ? root.tr("editor.source-unavailable") : root.tr("editor.open-qml-detail")
          iconName: "folder-open"
          actionLabel: root.tr("editor.choose-file")
          actionEnabled: !root._fileRequest
          onChosen: fileDialog.open()
        }

        PickerRow {
          readonly property var offer: root._fileOffer?.offer
          Layout.fillWidth: true
          visible: !!offer
          name: offer ? root.tr(offer.plugin ? "editor.file-part-of-plugin" : "editor.file-part-of-unaddable-plugin",
            {file: root._fileOffer.item.name, plugin: offer.name}) : ""
          iconName: "apps"
          actionLabel: offer?.plugin ? root.tr("editor.add-named-plugin", {plugin: offer.name}) : ""
          onChosen: root.choose(offer.plugin)
        }

        SectionLabel {
          visible: root._matchedFiles.length > 0
          text: root.tr("editor.previous-files")
        }

        Repeater {
          model: root._matchedFiles
          delegate: PickerRow {
            required property var modelData
            Layout.fillWidth: true
            name: modelData.name
            description: modelData.path
            iconName: "file"
            actionLabel: root.tr("editor.add")
            actionEnabled: !root._fileRequest
            onChosen: root.chooseFile(modelData)
          }
        }

        SectionLabel {
          visible: !!root.requestOpenFile && results.count > 0
          text: root.tr("editor.installed-plugins")
          Layout.bottomMargin: root.theme.marginS
        }
      }

      delegate: PickerRow {
        required property var modelData
        width: ListView.view.width
        height: implicitHeight
        name: modelData.name
        description: [modelData.example ? root.tr("editor.example") : "",
                      modelData.enabled ? "" : root.tr("editor.disabled")].filter(Boolean).join(" / ")
        previewDirectory: modelData.previewDirectory || ""
        iconName: "apps"
        actionLabel: root.tr("editor.add")
        onChosen: root.choose(modelData)
      }
    }

    Text {
      Layout.fillWidth: true
      visible: results.count === 0 && root._matchedFiles.length === 0
      text: search.text.trim() ? root.tr(root.requestOpenFile ? "editor.no-workspace-match" : "editor.no-match")
        : root.tr("editor.no-installed")
      color: root.theme.mOnSurface
      elide: Text.ElideRight
      font.pixelSize: root.theme.fontSizeM
    }
  }

  component SectionLabel: Text {
    Layout.fillWidth: true
    Layout.topMargin: root.theme.marginS
    color: root.theme.mOnSurfaceVariant
    elide: Text.ElideRight
    font.pixelSize: root.theme.fontSizeS
    font.weight: root.theme.fontWeightSemiBold
  }

  component PickerRow: Rectangle {
        id: tile
        required property string name
        required property string iconName
        required property string actionLabel
        property string description: ""
        property string previewDirectory: ""
        property bool actionEnabled: true
        signal chosen

        implicitHeight: row.implicitHeight + 2 * root.theme.marginM
        radius: root.theme.radiusS
        color: root.theme.mSurfaceVariant

        function previewSource(directory) {
          if (!directory || previewFiles.status !== FolderListModel.Ready || previewFiles.count !== 1)
            return "";
          // A recycled delegate can still have rows from its previous folder.
          return previewFiles.get(0, "filePath") === directory + "/preview.png"
            ? previewFiles.folder.toString() + "/preview.png" : "";
        }

        FolderListModel {
          id: previewFiles
          folder: tile.previewDirectory
            ? "file://" + tile.previewDirectory.split("/").map(part => encodeURIComponent(part)).join("/") : ""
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
              icon: tile.iconName
              color: root.theme.mOnSurfaceVariant
              visible: preview.status !== Image.Ready
            }

            Image {
              id: preview
              objectName: "playgroundInstalledPreview"
              anchors.fill: parent
              source: tile.previewSource(tile.previewDirectory)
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
              text: tile.name
              textFormat: Text.PlainText
              elide: Text.ElideRight
              color: root.theme.mOnSurface
              font.pixelSize: root.theme.fontSizeM
              font.weight: root.theme.fontWeightSemiBold
            }

            Text {
              objectName: "playgroundResultStatus"
              Layout.fillWidth: true
              text: tile.description
              textFormat: Text.PlainText
              visible: text !== ""
              elide: Text.ElideRight
              color: root.theme.mOnSurfaceVariant
              font.pixelSize: root.theme.fontSizeS
            }
          }

          NButton {
            objectName: "playgroundChoose"
            text: tile.actionLabel
            visible: text !== ""
            enabled: tile.actionEnabled
            keyboardAccessible: true
            onClicked: tile.chosen()
          }
        }
  }
}
