import QtQuick
import Quickshell.Io
import qs.Commons

Item {
  property var pluginApi: null

  Component.onCompleted: {
    if (pluginApi) {
      Logger.i("FileSearch", "Plugin initialized");
    }
  }

  IpcHandler {
    target: "plugin:file-search"

    // Toggle launcher in file search mode
    function toggle() {
      pluginApi?.requestLauncher?.({ action: "toggle", query: ">file ", matchPrefix: ">file" });
    }

    // Open launcher with file search and specific query
    function search(query: string) {
      pluginApi?.requestLauncher?.({ action: "open", query: ">file " + (query || "") });
    }
  }
}
