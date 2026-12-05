import QtQuick
import QtQuick.Layouts

import qs.Commons
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  spacing: root.theme.marginM
  Layout.fillWidth: true

  /***************************
  * PROPERTIES
  ***************************/
  required property var pluginApi
  required enabled

  /***************************
  * COMPONENTS
  ***************************/
  Connections {
    target: pluginApi
    function onPluginSettingsChanged() {
      // Update the local properties on change
    }
  }

  /********************************
  * Save settings functionality
  ********************************/
  function saveSettings() {
    if (pluginApi == null) {
      Logger.e("mpvpaper", "Cannot save: pluginApi is null");
      return;
    }
  }
}
