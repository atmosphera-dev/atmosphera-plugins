// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  spacing: root.theme.marginM

  // Properties to receive data from parent
  required property var pluginApi
  readonly property var widgetMetadata: pluginApi.manifest.metadata.defaultSettings

  property bool valueHideWhenIdle: (pluginApi.pluginSettings ?? widgetMetadata).hideWhenIdle
  property string valueColorName: (pluginApi.pluginSettings ?? widgetMetadata).colorName

  function stageFields(fields) {
    for (const key of Object.keys(fields))
      pluginApi.field(key)?.set(fields[key]);
  }

  NTextInput {
    id: widthInput
    Layout.fillWidth: true
    label: I18n.tr("common.width")
    description: I18n.tr("bar.audio-visualizer.width-description")
    text: String(pluginApi.pluginSettings?.width ?? widgetMetadata.width)
    placeholderText: I18n.tr("placeholders.enter-width-pixels")
    onTextEdited: stageFields({width: parseInt(text) || widgetMetadata.width})
    defaultValue: String(widgetMetadata.width)
  }

  NColorChoice {
    Layout.fillWidth: true
    label: I18n.tr("bar.audio-visualizer.color-name-label")
    description: I18n.tr("bar.audio-visualizer.color-name-description")
    currentKey: root.valueColorName
    onSelected: key => {
      root.valueColorName = key;
      stageFields({colorName: root.valueColorName});
    }
    defaultValue: widgetMetadata.colorName
  }

  NToggle {
    label: I18n.tr("bar.audio-visualizer.hide-when-idle-label")
    description: I18n.tr("bar.audio-visualizer.hide-when-idle-description")
    checked: valueHideWhenIdle
    onToggled: checked => {
      valueHideWhenIdle = checked;
      stageFields({hideWhenIdle: valueHideWhenIdle});
    }
    defaultValue: widgetMetadata.hideWhenIdle
  }
}
