import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  property var pluginApi: null
  readonly property var refreshIntervalField: pluginApi?.field("refreshInterval") ?? null
  readonly property var showGovernorField: pluginApi?.field("showGovernor") ?? null
  readonly property var showTurboField: pluginApi?.field("showTurbo") ?? null
  readonly property var compactModeField: pluginApi?.field("compactMode") ?? null

  // Edit copies
  readonly property int editRefreshInterval: root.refreshIntervalField?.value ?? 3000
  readonly property bool editShowGovernor: root.showGovernorField?.value ?? true
  readonly property bool editShowTurbo: root.showTurboField?.value ?? true
  readonly property bool editCompactMode: root.compactModeField?.value ?? false
  // Explicit field intents only; the selected session owns Apply/Reset.
  readonly property bool settingsDirty: false

  spacing: root.theme.marginL

  NText {
    visible: root.pluginApi?.scopeKind === "instance"
    Layout.fillWidth: true
    wrapMode: Text.WordWrap
    text: root.pluginApi?.tr("settings.shared-effect") ?? ""
  }

  NPluginSettingsField {
    field: root.compactModeField
    NToggle {
      Layout.fillWidth: true
      label: pluginApi?.tr("settings.compact.label")
      description: pluginApi?.tr("settings.compact.desc")
      checked: root.editCompactMode
      onToggled: checked => root.compactModeField.set(checked)
    }
  }

  NPluginSettingsField {
    field: root.showGovernorField
    NToggle {
      Layout.fillWidth: true
      label: pluginApi?.tr("settings.show-governor.label")
      description: pluginApi?.tr("settings.show-governor.desc")
      checked: root.editShowGovernor
      onToggled: checked => root.showGovernorField.set(checked)
    }
  }

  NPluginSettingsField {
    field: root.showTurboField
    NToggle {
      Layout.fillWidth: true
      label: pluginApi?.tr("settings.show-turbo.label")
      description: pluginApi?.tr("settings.show-turbo.desc")
      checked: root.editShowTurbo
      onToggled: checked => root.showTurboField.set(checked)
    }
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: root.theme.marginS

    NText {
      text: pluginApi?.tr("settings.refresh.label")
      pointSize: root.theme.fontSizeS
      font.weight: Font.Medium
      color: root.theme.mOnSurface
    }

    NText {
      text: pluginApi?.tr("settings.refresh.desc")
      pointSize: root.theme.fontSizeXS
      color: root.theme.mOnSurfaceVariant
      Layout.fillWidth: true
      wrapMode: Text.WordWrap
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: root.theme.marginM

      NPluginSettingsField {
        field: root.refreshIntervalField
        NSlider {
          id: rangeEditRefreshInterval
          objectName: "settings-range-editRefreshInterval"
          Layout.fillWidth: true
          from: 1000
          to: 10000
          stepSize: 500
          value: root.editRefreshInterval
          onMoved: root.refreshIntervalField.set(value)
        }
      }

      NText {
        text: (root.editRefreshInterval / 1000).toFixed(1) + "s"
        pointSize: root.theme.fontSizeS
        font.family: Settings.data?.ui?.fontFixed ?? "monospace"
        color: root.theme.mOnSurface
        Layout.preferredWidth: 36 * root.theme.uiScaleRatio
        horizontalAlignment: Text.AlignRight
      }
    }
  }

  function saveSettings() {
    if (!pluginApi)
      return;
    pluginApi.saveSettings();
  }
}
