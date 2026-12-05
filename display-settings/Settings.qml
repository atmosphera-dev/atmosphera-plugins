import QtQuick
import QtQuick.Layouts
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var niriConfigPathField: pluginApi?.field("niriConfigPath") ?? null
  readonly property var iconColorField: pluginApi?.field("iconColor") ?? null

  readonly property string valueNiriConfigPath: root.niriConfigPathField?.value ?? "~/.config/niri/config.kdl"
  readonly property string valueIconColor: root.iconColorField?.value ?? "none"
  // Explicit field intents only; the selected session owns Apply/Reset.
  readonly property bool settingsDirty: false

  spacing: root.theme.marginL

  NText {
    visible: root.pluginApi?.scopeKind === "instance"
    Layout.fillWidth: true
    wrapMode: Text.Wrap
    text: root.pluginApi?.tr("settings.shared-effect") ?? ""
  }

  ColumnLayout {
    spacing: root.theme.marginM
    Layout.fillWidth: true

    NPluginSettingsField {
      field: root.niriConfigPathField
      NTextInput {
        tooltipApi: root.pluginApi
        Layout.fillWidth: true
        label: pluginApi?.tr("settings.niriConfigPath.label")
        description: pluginApi?.tr("settings.niriConfigPath.description")
        placeholderText: "~/.config/niri/config.kdl"
        text: root.valueNiriConfigPath
        onEditCommitted: root.niriConfigPathField.set(text)
      }
    }

    NPluginSettingsField {
      field: root.iconColorField
      NColorChoice {
        tooltipApi: root.pluginApi
        label: pluginApi?.tr("settings.iconColor.label")
        description: pluginApi?.tr("settings.iconColor.description")
        currentKey: root.valueIconColor
        onSelected: key => root.iconColorField.set(key)
      }
    }
  }

  function saveSettings() {
    if (!pluginApi)
      return;
    pluginApi.saveSettings();
  }
  Connections {
    target: root.pluginApi
    function onSettingsCompleted(result) {
      if ((result.status === "saved" || result.status === "nothing_to_save") && result.refreshState === "current")
        root.pluginApi.mainInstance?.refreshConfig(root.pluginApi.runtimeContext);
    }
  }
}
