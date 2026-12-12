pragma ComponentBehavior: Bound

import QtQuick

// The host editor owns staging, Apply and dismissal. FilterControls has no
// presentation-policy dependency: it only reads and forwards field edits.
FilterControls {
  id: root
  required property var pluginApi
  theme: pluginApi.theme
  fieldFor: key => pluginApi.field(key)
  translate: key => pluginApi.tr(key)
  readonly property bool settingsDirty: false

  function saveSettings() {
    root.pluginApi.saveSettings();
  }
}
