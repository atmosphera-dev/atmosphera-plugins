import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var refreshIntervalField: pluginApi?.field("refreshInterval") ?? null
  readonly property var connectedColorField: pluginApi?.field("connectedColor") ?? null
  readonly property var disconnectedColorField: pluginApi?.field("disconnectedColor") ?? null

  readonly property int editRefreshInterval: root.refreshIntervalField?.value || 5000
  readonly property string editConnectedColor: root.connectedColorField?.value || "primary"
  readonly property string editDisconnectedColor: root.disconnectedColorField?.value || "none"
  // Explicit field intents only; the selected session owns Apply/Reset.
  readonly property bool settingsDirty: false

  spacing: root.theme.marginM

  NText {
    visible: root.pluginApi?.scopeKind === "instance"
    Layout.fillWidth: true
    wrapMode: Text.WordWrap
    text: root.pluginApi?.tr("settings.shared-observation") ?? ""
  }

  NText {
    text: pluginApi?.tr("settings.title")
    font.pointSize: root.theme.fontSizeXL
    font.bold: true
  }

  NText {
    text: pluginApi?.tr("settings.description")
    color: root.theme.mSecondary
    Layout.fillWidth: true
    wrapMode: Text.Wrap
  }

  NDivider {
    Layout.fillWidth: true
    Layout.topMargin: root.theme.marginM
    Layout.bottomMargin: root.theme.marginM
  }

  NPluginSettingsField {
    field: root.connectedColorField
    NColorChoice {
      tooltipApi: root.pluginApi
      label: pluginApi?.tr("settings.connected-color")
      description: pluginApi?.tr("settings.connected-color-desc")
      currentKey: root.editConnectedColor
      onSelected: key => root.connectedColorField.set(key)
    }
  }

  NPluginSettingsField {
    field: root.disconnectedColorField
    NColorChoice {
      tooltipApi: root.pluginApi
      label: pluginApi?.tr("settings.disconnected-color")
      description: pluginApi?.tr("settings.disconnected-color-desc")
      currentKey: root.editDisconnectedColor
      onSelected: key => root.disconnectedColorField.set(key)
    }
  }

  NDivider {
    Layout.fillWidth: true
    Layout.topMargin: root.theme.marginM
    Layout.bottomMargin: root.theme.marginM
  }

  NLabel {
    label: pluginApi?.tr("settings.refresh-interval")
    description: pluginApi?.tr("settings.refresh-interval-desc") + " (" + root.editRefreshInterval + " ms)"
  }

  NPluginSettingsField {
    field: root.refreshIntervalField
    NSlider {
      id: rangeEditRefreshInterval
      objectName: "settings-range-editRefreshInterval"
      Layout.fillWidth: true
      from: 1000
      to: 60000
      stepSize: 1000
      value: root.editRefreshInterval
      onMoved: root.refreshIntervalField.set(value)
    }
  }

  function saveSettings() {
    if (!pluginApi)
      return;

    pluginApi.saveSettings(function (result) {
      if (result && (result.status === "saved" || result.status === "nothing_to_save") && result.refreshState === "current")
        Logger.i("CloudflareWarp", "Settings saved");
    });
  }
}
