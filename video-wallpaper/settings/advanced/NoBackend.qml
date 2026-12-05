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
  // Orientation
  NLabel {
    label: root.pluginApi?.tr("settings.advanced.no_backend.label")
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
