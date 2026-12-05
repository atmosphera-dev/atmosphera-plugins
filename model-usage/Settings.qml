import QtQuick
import QtQuick.Layouts
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property color sectionBackgroundColor: root.theme.mSurfaceVariant

  readonly property var barCycleIntervalSecField: pluginApi?.field("barCycleIntervalSec") ?? null
  readonly property var barDisplayModeField: pluginApi?.field("barDisplayMode") ?? null
  readonly property var barMetricField: pluginApi?.field("barMetric") ?? null
  readonly property var providersField: pluginApi?.field("providers") ?? null
  readonly property var refreshIntervalSecField: pluginApi?.field("refreshIntervalSec") ?? null
  // Effective values for presentation; only explicit control intents submit.
  readonly property var editSettings: pluginApi?.pluginSettings ?? ({})
  readonly property int editCycleInterval: barCycleIntervalSecField?.value ?? 5
  readonly property int editRefreshInterval: refreshIntervalSecField?.value ?? 30
  // Explicit field intents only; the selected session owns Apply/Reset.
  readonly property bool settingsDirty: false

  function setField(key, value) {
    return pluginApi.field(key).set(value);
  }

  // providers is one atomic map: a member control's intent is the whole map.
  function setProvider(provider, key, value) {
    var providers = Object.assign({}, providersField?.value);
    providers[provider] = Object.assign({}, providers[provider]);
    providers[provider][key] = value;
    return setField("providers", providers);
  }

  // Completion observer only; native publication belongs to the session.
  function saveSettings() {
    pluginApi.saveSettings();
  }

  spacing: root.theme.marginL

  NText {
    visible: root.pluginApi?.scopeKind === "instance"
    Layout.fillWidth: true
    text: root.pluginApi?.tr("settings.shared-effect") ?? ""
    wrapMode: Text.WordWrap
  }

  NText {
    text: "Model Usage Settings"
    pointSize: root.theme.fontSizeXL
    font.weight: root.theme.fontWeightBold
    color: root.theme.mOnSurface
    Layout.fillWidth: true
  }

  Rectangle {
    Layout.fillWidth: true
    color: root.sectionBackgroundColor
    radius: root.theme.radiusS
    implicitHeight: generalColumn.implicitHeight + root.theme.marginXL

    ColumnLayout {
      id: generalColumn
      anchors {
        left: parent.left
        right: parent.right
        top: parent.top
        margins: root.theme.marginL
      }
      spacing: root.theme.marginM

      NText {
        text: "General"
        pointSize: root.theme.fontSizeL
        font.weight: root.theme.fontWeightSemiBold
        color: root.theme.mPrimary
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginXS

        NText {
          text: "Bar display mode"
          pointSize: root.theme.fontSizeM
          font.weight: root.theme.fontWeightSemiBold
          color: root.theme.mOnSurface
        }
        NText {
          text: "Show active provider or cycle between enabled providers"
          pointSize: root.theme.fontSizeXS
          color: root.theme.mOnSurfaceVariant
        }

        NPluginSettingsField {
          field: root.barDisplayModeField
          NComboBox {
            Layout.fillWidth: true
            model: [
              {
                key: "active",
                name: "Active provider"
              },
              {
                key: "cycle",
                name: "Cycle providers"
              }
            ]
            currentKey: editSettings?.barDisplayMode ?? "active"
            onSelected: key => {
              root.setField("barDisplayMode", key);
            }
          }
        }
      }

      ColumnLayout {
        visible: (editSettings?.barDisplayMode ?? "active") === "cycle"
        Layout.fillWidth: true
        spacing: root.theme.marginXS

        NText {
          text: "Cycle interval (seconds)"
          pointSize: root.theme.fontSizeM
          font.weight: root.theme.fontWeightSemiBold
          color: root.theme.mOnSurface
        }

        NPluginSettingsField {
          field: root.barCycleIntervalSecField
          NSpinBox {
            id: cycleInput
            objectName: "settings-range-editCycleInterval"
            from: 2
            to: 60
            value: root.editCycleInterval
            stepSize: 1
            requestValue: value => root.barCycleIntervalSecField.set(value)
          }
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginXS

        NText {
          text: "Bar metric"
          pointSize: root.theme.fontSizeM
          font.weight: root.theme.fontWeightSemiBold
          color: root.theme.mOnSurface
        }
        NText {
          text: "What number to show in the bar capsule"
          pointSize: root.theme.fontSizeXS
          color: root.theme.mOnSurfaceVariant
        }

        NPluginSettingsField {
          field: root.barMetricField
          NComboBox {
            Layout.fillWidth: true
            model: [
              {
                key: "prompts",
                name: "Prompts"
              },
              {
                key: "tokens",
                name: "Tokens"
              },
              {
                key: "usage",
                name: "Usage %"
              }
            ]
            currentKey: editSettings?.barMetric ?? "prompts"
            onSelected: key => {
              root.setField("barMetric", key);
            }
          }
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginXS

        NText {
          text: "Refresh interval (seconds)"
          pointSize: root.theme.fontSizeM
          font.weight: root.theme.fontWeightSemiBold
          color: root.theme.mOnSurface
        }
        NText {
          text: "Fallback polling interval when file watch misses changes"
          pointSize: root.theme.fontSizeXS
          color: root.theme.mOnSurfaceVariant
        }

        NPluginSettingsField {
          field: root.refreshIntervalSecField
          NSpinBox {
            id: refreshInput
            objectName: "settings-range-editRefreshInterval"
            from: 5
            to: 300
            value: root.editRefreshInterval
            stepSize: 5
            requestValue: value => root.refreshIntervalSecField.set(value)
          }
        }
      }
    }
  }

  NPluginSettingsField {
    field: root.providersField
    Rectangle {
      Layout.fillWidth: true
      color: root.sectionBackgroundColor
      radius: root.theme.radiusS
      implicitHeight: providersColumn.implicitHeight + root.theme.marginXL

      ColumnLayout {
        id: providersColumn
        anchors {
          left: parent.left
          right: parent.right
          top: parent.top
          margins: root.theme.marginL
        }
        spacing: root.theme.marginM

        NText {
          text: "Providers"
          pointSize: root.theme.fontSizeL
          font.weight: root.theme.fontWeightSemiBold
          color: root.theme.mPrimary
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginM
          NToggle {
            checked: editSettings?.providers?.claude?.enabled ?? true
            onToggled: value => {
              root.setProvider("claude", "enabled", value);
            }
          }
          NText {
            text: "Claude Code"
            pointSize: root.theme.fontSizeM
            color: root.theme.mOnSurface
            Layout.fillWidth: true
          }
          NText {
            text: "Local files"
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurfaceVariant
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginM
          NToggle {
            checked: editSettings?.providers?.codex?.enabled ?? true
            onToggled: value => {
              root.setProvider("codex", "enabled", value);
            }
          }
          NText {
            text: "Codex"
            pointSize: root.theme.fontSizeM
            color: root.theme.mOnSurface
            Layout.fillWidth: true
          }
          NText {
            text: "Local files"
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurfaceVariant
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginM
          NToggle {
            checked: editSettings?.providers?.copilot?.enabled ?? false
            onToggled: value => {
              root.setProvider("copilot", "enabled", value);
            }
          }
          NText {
            text: "Copilot"
            pointSize: root.theme.fontSizeM
            color: root.theme.mOnSurface
            Layout.fillWidth: true
          }
          NText {
            text: "GitHub auth"
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurfaceVariant
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginM
          NToggle {
            checked: editSettings?.providers?.gemini?.enabled ?? false
            onToggled: value => {
              root.setProvider("gemini", "enabled", value);
            }
          }
          NText {
            text: pluginApi?.tr("settings.providers.gemini.name")
            pointSize: root.theme.fontSizeM
            color: root.theme.mOnSurface
            Layout.fillWidth: true
          }
          NText {
            text: pluginApi?.tr("settings.providers.gemini.source")
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurfaceVariant
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginXS

          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginM
            NToggle {
              checked: editSettings?.providers?.openrouter?.enabled ?? false
              onToggled: value => {
                root.setProvider("openrouter", "enabled", value);
              }
            }
            NText {
              text: "OpenRouter"
              pointSize: root.theme.fontSizeM
              color: root.theme.mOnSurface
              Layout.fillWidth: true
            }
            NText {
              text: "API key"
              pointSize: root.theme.fontSizeXS
              color: root.theme.mOnSurfaceVariant
            }
          }

          NTextInput {
            tooltipApi: root.pluginApi
            visible: editSettings?.providers?.openrouter?.enabled ?? false
            Layout.fillWidth: true
            Layout.leftMargin: root.theme.marginXL
            placeholderText: "OPENROUTER_API_KEY env var or enter key here"
            text: editSettings?.providers?.openrouter?.apiKey ?? ""

            onEditCommitted: root.setProvider("openrouter", "apiKey", text)
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginXS

          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginM
            NToggle {
              checked: editSettings?.providers?.zen?.enabled ?? false
              onToggled: value => {
                root.setProvider("zen", "enabled", value);
              }
            }
            NText {
              text: "Zen (opencode.ai)"
              pointSize: root.theme.fontSizeM
              color: root.theme.mOnSurface
              Layout.fillWidth: true
            }
            NText {
              text: "API key"
              pointSize: root.theme.fontSizeXS
              color: root.theme.mOnSurfaceVariant
            }
          }

          NTextInput {
            tooltipApi: root.pluginApi
            visible: editSettings?.providers?.zen?.enabled ?? false
            Layout.fillWidth: true
            Layout.leftMargin: root.theme.marginXL
            placeholderText: "OPENCODE_ZEN_API_KEY / OPENCODE_API_KEY env var or enter key here"
            text: editSettings?.providers?.zen?.apiKey ?? ""

            onEditCommitted: root.setProvider("zen", "apiKey", text)
          }
        }
      }
    }
  }

  Item {
    Layout.fillHeight: true
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: root.theme.marginM

    Item {
      Layout.fillWidth: true
    }

    NButton {
      text: "Reset"
      // One multi-field Reset of every declared preference on this page.
      onClicked: pluginApi.resetFields(["barCycleIntervalSec", "barDisplayMode", "barMetric", "providers", "refreshIntervalSec"])
    }
  }
}
