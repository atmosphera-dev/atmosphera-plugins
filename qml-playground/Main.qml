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
    }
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
