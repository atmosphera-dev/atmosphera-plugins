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

  property string valueDisplayMode: (pluginApi.pluginSettings ?? widgetMetadata).displayMode
  property string valueMiddleClickCommand: (pluginApi.pluginSettings ?? widgetMetadata).middleClickCommand
  property string valueIconColor: (pluginApi.pluginSettings ?? widgetMetadata).iconColor
  property string valueTextColor: (pluginApi.pluginSettings ?? widgetMetadata).textColor

  function saveSettings(fields) {
    for (const key of Object.keys(fields))
      pluginApi.field(key)?.set(fields[key]);
  }

  NComboBox {
    label: I18n.tr("common.display-mode")
    description: I18n.tr("bar.volume.display-mode-description")
    minimumWidth: 200
    model: [
      {
        "key": "onhover",
        "name": I18n.tr("display-modes.on-hover")
      },
      {
        "key": "alwaysShow",
        "name": I18n.tr("display-modes.always-show")
      },
      {
        "key": "alwaysHide",
        "name": I18n.tr("display-modes.always-hide")
      }
    ]
    currentKey: valueDisplayMode
    onSelected: key => {
      valueDisplayMode = key;
      saveSettings({displayMode: valueDisplayMode});
    }
    defaultValue: widgetMetadata.displayMode
  }

  NColorChoice {
    label: I18n.tr("common.select-icon-color")
    currentKey: valueIconColor
    onSelected: key => {
      valueIconColor = key;
      saveSettings({iconColor: valueIconColor});
    }
    defaultValue: widgetMetadata.iconColor
  }

  NColorChoice {
    currentKey: valueTextColor
    onSelected: key => {
      valueTextColor = key;
      saveSettings({textColor: valueTextColor});
    }
    defaultValue: widgetMetadata.textColor
  }

  // Middle click command
  NTextInput {
    label: I18n.tr("bar.custom-button.middle-click-label")
    description: I18n.tr("panels.audio.on-middle-clicked-description")
    placeholderText: I18n.tr("panels.audio.external-mixer-placeholder")
    text: valueMiddleClickCommand
    onTextEdited: {
      valueMiddleClickCommand = text;
      saveSettings({middleClickCommand: valueMiddleClickCommand});
    }
    defaultValue: widgetMetadata.middleClickCommand
  }
}
