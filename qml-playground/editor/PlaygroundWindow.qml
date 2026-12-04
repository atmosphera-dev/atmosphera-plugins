pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Widgets
import "Documents.js" as Documents
import "../EditorFiles.js" as EditorFiles

FloatingWindow {
  id: root

  required property var theme
  required property var tr
  required property var installedPlugins
  required property var previewEntries
  required property var stagePreview
  required property var previewCurrent
  required property var readFile
  required property var openEditorFiles
  required property var newFile
  required property var deleteAddedFile
  property var workspacePlugins: []
  property var fileList: null
  property alias pickerWindow: picker
  readonly property alias previewOwner: workspace
  property var documents: Documents.empty()
  readonly property int openedIndex: Documents.activeIndex(documents)
  readonly property var openedFile: documents.tabs[openedIndex] ?? null
  readonly property real scale: theme.uiScaleRatio

  title: tr("editor.title")
  visible: false
  implicitWidth: 1440 * scale
  implicitHeight: 900 * scale
  minimumSize: Qt.size(720 * scale, 480 * scale)
  color: theme.mSurface
  onVisibleChanged: {
    if (!visible) {
      picker.closePicker();
      closeFiles();
      workspace.clear();
    } else {
      for (const plugin of workspacePlugins)
        workspace.load(plugin);
    }
  }

  function toggle() {
    visible = !visible;
    if (visible)
      contentItem.Window.window?.requestActivate();
  }

  function addPlugin(plugin) {
    if (workspacePlugins.some(row => row.pluginId === plugin.pluginId))
      return false;
    const owner = Object.assign({}, plugin);
    workspacePlugins = workspacePlugins.concat([owner]);
    if (visible)
      workspace.load(owner);
    return true;
  }

  function removePlugin(pluginId) {
    if (fileList?.request.owner.pluginId === pluginId)
      closeFiles();
    workspace.remove(pluginId);
    documents = Documents.removePlugin(documents, pluginId);
    workspacePlugins = workspacePlugins.filter(row => row.pluginId !== pluginId);
  }

  function resetWorkspace() {
    closeFiles();
    workspace.clear();
    documents = Documents.empty();
    workspacePlugins = [];
  }

  function refreshPreview(key) {
    const plugin = workspacePlugins.find(row => row.pluginId === key);
    if (visible && plugin)
      workspace.schedule(plugin);
  }

  function openFile(key, file) {
    const plugin = workspacePlugins.find(row => row.pluginId === key);
    if (!plugin)
      return;
    const next = Documents.select(documents, key, file, plugin.name);
    documents = next.state;
    if (next.request)
      readFile(key, file).then(result => root.finishRead(next.request, result),
                              () => root.finishRead(next.request, {ok: false}));
  }

  function finishRead(request, result) {
    documents = Documents.settle(documents, request, result);
  }

  function showFiles() {
    if (fileList) {
      closeFiles();
      return;
    }
    const owner = EditorFiles.chooseOwner(workspacePlugins, openedFile);
    if (owner)
      loadFiles(owner, []);
  }

  function loadFiles(owner, rows) {
    const request = {owner};
    fileList = {request, rows, busy: true, error: ""};
    openEditorFiles(owner.pluginId).then(result => finishFiles(request, result));
  }

  function finishFiles(request, result) {
    if (EditorFiles.accepts(workspacePlugins, fileList?.request, request))
      fileList = {request, rows: result.ok ? result.value : [], busy: false, error: result.ok ? "" : "editor.files-unavailable"};
  }

  function closeFiles() {
    fileList = null;
  }

  function openListedFile(file) {
    if (!fileList || fileList.busy)
      return;
    const key = fileList.request.owner.pluginId;
    closeFiles();
    openFile(key, file);
  }

  function changeFiles(file, removing) {
    const list = fileList;
    if (!list || list.busy || (removing && !list.rows.some(row => row.path === file && row.canDelete)))
      return;
    const key = list.request.owner.pluginId;
    fileList = Object.assign({}, list, {busy: true, error: ""});
    const operation = removing ? deleteAddedFile(key, file) : newFile(key, file);
    operation.then(result => finishFileChange(list, file, removing, result));
  }

  function finishFileChange(list, file, removing, result) {
    const request = list.request;
    const key = request.owner.pluginId;
    if (result.ok && removing && EditorFiles.owns(workspacePlugins, request))
      documents = Documents.removeFile(documents, key, file);
    if (!EditorFiles.accepts(workspacePlugins, fileList?.request, request))
      return;
    if (!result.ok) {
      fileList = Object.assign({}, list, {busy: false, error: removing ? "editor.file-delete-failed" : "editor.file-create-failed"});
      return;
    }
    if (!removing)
      openFile(key, file);
    loadFiles(request.owner, list.rows);
  }

  AddPluginWindow {
    id: picker
    parentWindow: root
    theme: root.theme
    tr: root.tr
    onPluginAdded: plugin => root.addPlugin(plugin)
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: 0

    RowLayout {
      objectName: "playgroundTitleBand"
      Layout.fillWidth: true
      Layout.preferredHeight: 55 * root.scale
      Layout.leftMargin: root.theme.margin2S
      Layout.rightMargin: root.theme.marginL
      spacing: root.theme.marginL

      Text {
        text: root.title
        color: root.theme.mOnSurface
        font.pixelSize: 16 * root.scale
        font.weight: root.theme.fontWeightSemiBold
      }

      Flickable {
        id: pills
        Layout.fillWidth: true
        Layout.preferredHeight: pillRow.implicitHeight
        contentWidth: pillRow.width
        contentHeight: pillRow.height
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.HorizontalFlick
        clip: true

        RowLayout {
          id: pillRow
          spacing: root.theme.marginS

          Repeater {
            model: root.workspacePlugins
            delegate: PluginPill {
              required property var modelData
              theme: root.theme
              label: modelData.name
              removeLabel: root.tr("editor.remove", {plugin: label})
              onRemoved: root.removePlugin(modelData.pluginId)
            }
          }

          WindowIconButton {
            objectName: "playgroundAdd"
            theme: root.theme
            iconName: "plus"
            label: root.tr("editor.picker")
            rounded: true
            onClicked: picker.open(root.installedPlugins(), root.workspacePlugins)
          }
        }
      }

      NButton {
        objectName: "playgroundReset"
        text: root.tr("editor.reset")
        keyboardAccessible: true
        outlined: true
        backgroundColor: root.theme.mOnSurface
        enabled: root.workspacePlugins.length > 0
        onClicked: root.resetWorkspace()
      }

      WindowIconButton {
        theme: root.theme
        iconName: root.fullscreen ? "minimize" : "maximize"
        label: root.tr(root.fullscreen ? "editor.normal" : "editor.fullscreen")
        onClicked: root.fullscreen = !root.fullscreen
      }

      WindowIconButton {
        theme: root.theme
        iconName: "x"
        label: root.tr("editor.close")
        onClicked: root.visible = false
      }
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: root.theme.borderS
      color: root.theme.mOutline
    }

    RowLayout {
      Layout.fillWidth: true
      Layout.fillHeight: true
      spacing: 0

      Workspace {
        id: workspace
        theme: root.theme
        tr: root.tr
        previewEntries: root.previewEntries
        stagePreview: root.stagePreview
        previewCurrent: root.previewCurrent
        openedFile: root.openedFile
        onFileRequested: (key, file) => root.openFile(key, file)
        Layout.fillWidth: true
        Layout.fillHeight: true
      }

      Rectangle {
        Layout.fillHeight: true
        Layout.preferredWidth: root.theme.borderS
        color: root.theme.mOutline
      }

      EditorPane {
        theme: root.theme
        tr: root.tr
        hasWorkspacePlugins: root.workspacePlugins.length > 0
        tabs: root.documents.tabs
        openedIndex: root.openedIndex
        fileList: root.fileList
        onTabRequested: (key, file) => root.openFile(key, file)
        onFilesRequested: root.showFiles()
        onFilesDismissed: root.closeFiles()
        onFileRequested: file => root.openListedFile(file)
        onNewFileRequested: file => root.changeFiles(file, false)
        onDeleteFileRequested: file => root.changeFiles(file, true)
        Layout.fillHeight: true
        Layout.preferredWidth: Math.min(820 * root.scale, root.width * 820 / 1920)
      }
    }
  }
}
