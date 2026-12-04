import QtQuick
import QtQuick.Layouts
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  property var pluginApi: null
  NText {
    Layout.fillWidth: true
    visible: root.pluginApi?.scopeKind === "instance"
    text: root.pluginApi?.tr("settings.shared-effect") ?? ""
    wrapMode: Text.WordWrap
    color: root.theme.mOnSurfaceVariant
    pointSize: root.theme.fontSizeS
  }
  readonly property var haUrlField: pluginApi?.field("haUrl") ?? null
  readonly property var haTokenField: pluginApi?.field("haToken") ?? null

  // Local state
  readonly property string editUrl: root.haUrlField?.value ?? ""
  readonly property string editToken: root.haTokenField?.value ?? ""
  property bool _applyEffectPending: false
  // Explicit field intents only; the selected session owns Apply/Reset.
  readonly property bool settingsDirty: false
  Connections {
    target: root.pluginApi
    function onSettingsCompleted(result) {
      if (!root._applyEffectPending || !result || (result.status !== "saved" && result.status !== "nothing_to_save") || result.refreshState !== "current")
        return;
      root._applyEffectPending = false;
      root.pluginApi.mainInstance?.settingsConsumerFor(root.pluginApi.runtimeContext)?.reloadSettings();
    }
  }

  spacing: root.theme.marginM

  NPluginSettingsField {
    field: root.haUrlField
    NTextInput {
      tooltipApi: root.pluginApi
      Layout.fillWidth: true
      label: pluginApi?.tr("settings.url_label")
      placeholderText: pluginApi?.tr("settings.url_placeholder")
      text: root.editUrl
      onEditCommitted: root.haUrlField.set(text)
    }
  }

  NPluginSettingsField {
    field: root.haTokenField
    NTextInput {
      tooltipApi: root.pluginApi
      Layout.fillWidth: true
      label: pluginApi?.tr("settings.token_label")
      placeholderText: pluginApi?.tr("settings.token_placeholder")
      text: root.editToken
      onEditCommitted: root.haTokenField.set(text)
    }
  }

  function saveSettings() {
    if (pluginApi.saveSettings() !== false)
      root._applyEffectPending = true;
  }
}
