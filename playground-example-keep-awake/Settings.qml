// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/Settings/Bar/WidgetSettings/KeepAwakeSettings.qml.
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  spacing: root.theme.marginM

  required property var pluginApi
  readonly property bool settingsDirty: false
  readonly property var widgetData: pluginApi.pluginSettings ?? ({})
  readonly property var widgetMetadata: pluginApi.manifest.metadata.defaultSettings

  property string valueIconColor: widgetData.iconColor !== undefined ? widgetData.iconColor : widgetMetadata.iconColor
  property string valueTextColor: widgetData.textColor !== undefined ? widgetData.textColor : widgetMetadata.textColor

  function saveSettings(fields) {
    for (const key of Object.keys(fields ?? {}))
      pluginApi.field(key)?.set(fields[key]);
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
}
