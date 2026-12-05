import QtQuick
import QtQuick.Layouts
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var iconColorField: pluginApi?.field("iconColor") ?? null

  readonly property string iconColor: root.iconColorField?.value ?? "none"
  // Explicit field intents only; the selected session owns Apply/Reset.
  readonly property bool settingsDirty: false

  spacing: root.theme.marginL

  ColumnLayout {
    spacing: root.theme.marginM
    Layout.fillWidth: true

    NPluginSettingsField {
      field: root.iconColorField
      NColorChoice {
        tooltipApi: root.pluginApi
        label: pluginApi?.tr("settings.iconColor.label")
        description: pluginApi?.tr("settings.iconColor.desc")
        currentKey: root.iconColor
        onSelected: key => root.iconColorField.set(key)
      }
    }
  }

  function saveSettings() {
    if (!pluginApi) {
      return;
    }
    pluginApi.saveSettings();
  }
}
