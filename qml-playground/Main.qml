pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "editor"

Item {
  id: root

  required property var pluginApi
  readonly property alias backend: engine
  readonly property PlaygroundWindow editorWindow: editor.item as PlaygroundWindow

  Backend {
    id: engine
    pluginApi: root.pluginApi
  }

  LazyLoader {
    id: editor
    component: PlaygroundWindow {
      theme: root.pluginApi.theme
      tr: (key, args) => root.pluginApi.tr(key, args || {})
      installedPlugins: () => engine.editorPlugins()
      previewEntries: key => engine.previewEntries(key)
      stagePreview: key => engine.stageIslandPreview(key)
      previewCurrent: (key, staged) => engine.previewCurrent(key, staged)
      readFile: (key, file) => engine.readFile(key, file)
      recoverDraft: key => engine.recoverDraft(key)
      recordDraft: (key, file, text) => engine.recordDraft(key, file, text)
      applyDraft: (key, id, generation) => engine.applyDraft(key, id, generation)
      openEditorFiles: key => engine.openEditorFiles(key)
      newFile: (key, file) => engine.newFile(key, file)
      deleteAddedFile: (key, file) => engine.deleteAddedFile(key, file)
    }
  }

  Connections {
    target: engine
    function onDraftChanged(pluginId) { root.editorWindow?.refreshDraft(pluginId); }
    function onHistoryChanged(pluginId) { root.editorWindow?.refreshDraft(pluginId); }
  }

  function toggleEditor() {
    editor.active = true;
    editorWindow?.toggle();
  }

  IpcHandler {
    target: "plugin:qml-playground"
    function toggle(): void { root.toggleEditor(); }
  }
}
