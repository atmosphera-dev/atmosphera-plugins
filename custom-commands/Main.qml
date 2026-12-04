import QtQuick
import Quickshell.Io

Item {
  property var pluginApi: null

  IpcHandler {
    target: "plugin:custom-commands"
    function toggle() {
      pluginApi?.requestLauncher?.({ action: "toggle", query: ">run ", matchPrefix: ">run" });
    }
  }
}
