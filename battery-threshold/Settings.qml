import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.Commons
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var batteryDeviceField: pluginApi?.field("batteryDevice") ?? null
  readonly property var service: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.runtimeContext) ?? null
  property var batteryModel: []

  readonly property string editBatteryDevice: root.batteryDeviceField?.value || root.service?.batteries[0] || "/sys/class/power_supply/BAT0"
  // Explicit field intents only; the selected session owns Apply/Reset.
  readonly property bool settingsDirty: false
  property bool _applyEffectPending: false
  Connections {
    target: root.pluginApi
    function onSettingsCompleted(result) {
      if (!root._applyEffectPending || !result || (result.status !== "saved" && result.status !== "nothing_to_save") || result.refreshState !== "current")
        return;
      root._applyEffectPending = false;
      root.service?.refresh(root.editBatteryDevice);
      Logger.i("BatteryThreshold", "Current battery: " + root.pluginApi.pluginSettings.batteryDevice);
    }
  }

  spacing: root.theme.marginL

  NText {
    Layout.fillWidth: true
    text: pluginApi?.tr("settings.shared-device") ?? ""
    wrapMode: Text.WordWrap
    color: root.theme.mOnSurfaceVariant
  }

  NText {
    visible: !service?.isAvailable
    text: pluginApi?.tr("settings.no-battery-device")
    pointSize: root.theme.fontSizeM
    color: root.theme.mOnSurfaceVariant
  }

  NPluginSettingsField {
    field: root.batteryDeviceField
    visible: root.batteryModel.length > 0
    NComboBox {
      Layout.fillWidth: true
      label: pluginApi?.tr("settings.battery-device")
      description: pluginApi?.tr("settings.battery-device-desc")

      model: root.batteryModel

      currentKey: root.editBatteryDevice
      onSelected: key => root.batteryDeviceField.set(key)
    }
  }

  function refreshBatteryModel() {
    batteryModel = (service?.batteries ?? []).map(path => ({
      key: path,
      name: `${modelNameOf(path)} (${path.split("/").slice(-1)})`
    }));
  }
  Connections {
    target: root.service
    function onBatteriesChanged() { root.refreshBatteryModel(); }
  }
  onServiceChanged: refreshBatteryModel()
  Component.onCompleted: refreshBatteryModel()

  function modelNameOf(battery) {
    modelNameView.path = `${battery}/model_name`;
    modelNameView.reload();
    modelNameView.waitForJob();
    return modelNameView.text().trim();
  }

  FileView {
    id: modelNameView
    path: `${root.editBatteryDevice}/model_name`
    printErrors: false
  }

  function saveSettings() {
    if (pluginApi.saveSettings() !== false)
      root._applyEffectPending = true;
  }
}
