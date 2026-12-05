import QtQuick
import QtQuick.Layouts
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  property var pluginApi: null
  readonly property var vibranceValueField: pluginApi?.field("vibranceValue") ?? null
  readonly property var displayIndexField: pluginApi?.field("displayIndex") ?? null
  // Explicit field intents only; the selected session owns Apply/Reset.
  readonly property bool settingsDirty: false

  spacing: root.theme.marginM

  NText {
    visible: root.pluginApi?.scopeKind === "instance"
    Layout.fillWidth: true
    wrapMode: Text.Wrap
    text: root.pluginApi?.tr("settings.shared-effect") ?? ""
  }

  NPluginSettingsField {
    field: root.vibranceValueField
    spacing: root.theme.marginS

    NLabel {
      label: pluginApi?.tr("settings.vibrance-value")
      description: pluginApi?.tr("settings.vibrance-value-desc")
    }

    NSpinBox {
      id: vibranceSpinBox
      from: 0
      to: 1023
      stepSize: 64
      value: root.vibranceValueField?.value ?? 512
      requestValue: value => root.vibranceValueField.set(value)
    }
  }

  NDivider {
    Layout.fillWidth: true
    Layout.topMargin: root.theme.marginM
    Layout.bottomMargin: root.theme.marginM
  }

  NPluginSettingsField {
    field: root.displayIndexField
    spacing: root.theme.marginS

    NLabel {
      label: pluginApi?.tr("settings.display-index")
      description: pluginApi?.tr("settings.display-index-desc")
    }

    NSpinBox {
      id: displayIndexSpinBox
      from: 1
      to: 8
      stepSize: 1
      value: root.displayIndexField?.value ?? 1
      requestValue: value => root.displayIndexField.set(value)
    }
  }

  // Completion observer only; native publication belongs to the session.
  function saveSettings() {
    if (!pluginApi)
      return;
    pluginApi.saveSettings();
  }
}
