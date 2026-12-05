import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var delayField: pluginApi?.field("delay") ?? null

  readonly property int delay: root.delayField?.value ?? 1

  spacing: root.theme.marginL

  ColumnLayout {
    Layout.fillWidth: true
    spacing: root.theme.marginS

    NLabel {
      label: pluginApi?.tr("settings.delay.label")
      description: pluginApi?.tr("settings.delay.description")
    }

    NPluginSettingsField {
      field: root.delayField
      NSlider {
        id: rangeDelay
        objectName: "settings-range-delay"
        onMoved: root.delayField.set(value)
        Layout.fillWidth: true
        from: 1
        to: 36
        stepSize: 5
        value: root.delay
      }
    }
  }

  // Explicit field intents only; the selected session owns Apply/Reset.
  readonly property bool settingsDirty: false

  function saveSettings() {
    if (!pluginApi) {
      Logger.e("CoinFilp", "Cannot save settings: pluginApi is null");
      return;
    }

    pluginApi.saveSettings();
  }
}
