import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  property var pluginApi: null
  readonly property var threshold: pluginApi?.field("minimumThreshold")
  readonly property var background: pluginApi?.field("hideBackground")
  readonly property bool settingsDirty: false
  spacing: root.theme.marginM

  NPluginSettingsField {
    field: root.threshold
    spacing: root.theme.marginS
    NLabel {
      label: root.pluginApi?.tr("settings.minimumThreshold.label")
      description: root.pluginApi?.tr("settings.minimumThreshold.description")
    }
    NSlider {
      id: thresholdSlider
      Layout.fillWidth: true
      objectName: "settings-range-valueMinimumThreshold"
      from: 5
      to: 25
      value: root.threshold?.value ?? 10
      stepSize: 1
      onMoved: root.threshold.set(value)
    }
    NText {
      textFormat: Text.PlainText
      text: (root.pluginApi?.tr("settings.currentThreshold") || "").replace("{value}", thresholdSlider.value)
      color: root.theme.mOnSurfaceVariant
      font.pointSize: root.theme.fontSizeS
    }
  }
  NPluginSettingsField {
    field: root.background
    NToggle {
      Layout.fillWidth: true
      label: root.pluginApi?.tr("settings.hideBackground.label")
      description: root.pluginApi?.tr("settings.hideBackground.description")
      checked: root.background?.value ?? false
      onToggled: function (checked) {
        root.background.set(checked);
      }
    }
  }
  function saveSettings() {
    pluginApi.saveSettings(function (result) {
      if (result && (result.status === "saved" || result.status === "nothing_to_save") && result.refreshState === "current")
        Logger.i("Catwalk", "Settings saved successfully");
    });
  }
}
