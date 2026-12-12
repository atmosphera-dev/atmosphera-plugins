pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Widgets
import "Query.js" as Query

ColumnLayout {
  id: root
  required property var theme
  required property var fieldFor
  required property var translate
  readonly property var apiKeyField: fieldFor("apiKey")
  readonly property bool environmentKey: !!Quickshell.env("ATMOSPHERA_WALLHAVEN_API_KEY")
  readonly property bool hasKey: environmentKey || !!apiKeyField.value
  spacing: theme.marginM

  NPluginSettingsField {
    field: root.apiKeyField
    NTextInput {
      id: apiKey
      Layout.fillWidth: true
      label: root.translate("apikey-label")
      enabled: !root.environmentKey
      placeholderText: root.translate(root.environmentKey ? "apikey-managed-by-env" : "apikey-placeholder")
      text: root.environmentKey ? "" : root.apiKeyField.value
      inputItem.echoMode: TextInput.Password
      onEditCommitted: root.apiKeyField.set(apiKey.text)
    }
    NText {
      Layout.fillWidth: true
      text: root.translate("apikey-help")
      elide: Text.ElideRight
      pointSize: root.theme.fontSizeS
      color: root.theme.mOnSurfaceVariant
    }
  }

  NDivider { Layout.fillWidth: true }

  FilterChoice {
    field: root.fieldFor("sorting")
    label: root.translate("sorting-label")
    model: root.options(["date_added", "relevance", "random", "views", "favorites", "toplist"],
                        ["sorting-date-added", "sorting-relevance", "random", "sorting-views", "sorting-favorites", "sorting-toplist"])
  }

  FilterChoice {
    field: root.fieldFor("order")
    label: root.translate("order-label")
    model: root.options(["desc", "asc"], ["order-desc", "order-asc"])
  }

  FilterBits {
    field: root.fieldFor("purity")
    label: root.translate("purity-label")
    labels: [root.translate("purity-sfw"), root.translate("purity-sketchy"), root.translate("purity-nsfw")]
    enabledCount: root.hasKey ? 3 : 2
    shownValue: Query.effectivePurity(field.value, root.hasKey)
  }

  FilterChoice {
    field: root.fieldFor("ratios")
    label: root.translate("ratios-label")
    model: root.options(["", "landscape", "portrait"], ["ratios-any", "ratios-all-wide", "ratios-all-portrait"])
      .concat(["16x9", "16x10", "21x9", "32x9", "48x9", "9x16", "10x16", "9x18", "1x1", "3x2", "4x3", "5x4"].map(ratio => ({key: ratio, name: ratio})))
  }

  FilterBits {
    field: root.fieldFor("categories")
    label: root.translate("categories-label")
    labels: [root.translate("general"), root.translate("categories-anime"), root.translate("categories-people")]
    enabledCount: 3
  }

  NText {
    text: root.translate("resolution-label")
    color: root.theme.mOnSurface
  }

  FilterChoice {
    field: root.fieldFor("resolutionMode")
    label: root.translate("resolution-mode-label")
    model: root.options(["atleast", "exact"], ["resolution-atleast", "resolution-exact"])
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: root.theme.marginS

    ResolutionInput {
      field: root.fieldFor("resolutionWidth")
      label: root.translate("width")
    }
    NText { text: "x" }
    ResolutionInput {
      field: root.fieldFor("resolutionHeight")
      label: root.translate("height")
    }
  }

  function options(keys, labels) {
    return keys.map((key, index) => ({key: key, name: root.translate(labels[index])}));
  }

  component FilterChoice: NPluginSettingsField {
    id: choice
    required property string label
    required property var model
    RowLayout {
      Layout.fillWidth: true
      spacing: root.theme.marginM
      NText { text: choice.label }
      NComboBox {
        Layout.fillWidth: true
        Layout.minimumWidth: 200
        model: choice.model
        currentKey: choice.field.value
        onSelected: key => choice.field.set(key)
      }
    }
  }

  component FilterBits: NPluginSettingsField {
    id: bits
    required property string label
    required property var labels
    required property int enabledCount
    property string shownValue: field.value
    RowLayout {
      Layout.fillWidth: true
      spacing: root.theme.marginL
      NText { text: bits.label }
      Item { Layout.fillWidth: true }
      Repeater {
        model: bits.enabledCount
        delegate: NCheckbox {
          required property int index
          label: bits.labels[index]
          checked: bits.shownValue[index] === "1"
          onToggled: checked => bits.field.set(Query.changeBit(bits.field.value, index, checked))
        }
      }
    }
  }

  component ResolutionInput: NPluginSettingsField {
    id: dimension
    required property string label
    NTextInput {
      id: valueInput
      Layout.fillWidth: true
      label: dimension.label
      inputMethodHints: Qt.ImhDigitsOnly
      text: dimension.field.value
      inputItem.validator: RegularExpressionValidator { regularExpression: /[0-9]*/ }
      onEditCommitted: dimension.field.set(valueInput.text)
    }
  }
}
