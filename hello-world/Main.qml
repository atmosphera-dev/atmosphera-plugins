import QtQuick
import Quickshell.Io

Item {
  id: root
  property var pluginApi: null

  IpcHandler {
    target: "plugin:hello-world"
    function setMessage(message: string) {
      if (pluginApi && message) {
        // Update the plugin settings object
        pluginApi.pluginSettings.message = message;

        // Save to disk
        pluginApi.saveSettings();

        // Show confirmation
        root.pluginApi?.showToast?.({ kind: "notice", title: "Message updated to: " + message });
      }
    }
    function toggle() {
      if (pluginApi) {
        pluginApi.withCurrentScreen(screen => {
          pluginApi.openPanel(screen);
        });
      }
    }
  }
}
