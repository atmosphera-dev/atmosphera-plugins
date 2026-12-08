// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.System
import qs.Widgets

ColumnLayout {
  id: root
  spacing: root.theme.marginM
  width: 700

  required property var pluginApi
  readonly property var theme: pluginApi.theme
  readonly property var widgetData: pluginApi.pluginSettings ?? ({})
  readonly property var widgetMetadata: pluginApi.manifest.metadata.defaultSettings


  // Local state
  property string valueIconColor: widgetData.iconColor !== undefined ? widgetData.iconColor : widgetMetadata.iconColor

  function saveSettings(fields) {
    if (fields) {
      for (const key of Object.keys(fields))
        pluginApi.field(key)?.set(fields[key]);
    }
  }

  NColorChoice {
    label: I18n.tr("common.select-icon-color")
    currentKey: root.valueIconColor
    onSelected: key => {
      root.valueIconColor = key;
      saveSettings({iconColor: root.valueIconColor});
    }
    defaultValue: widgetMetadata.iconColor
  }
}
