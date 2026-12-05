import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.System
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  property var pluginApi: null
  property var widgetSettings: null
  signal settingsChanged(var settings)

  readonly property var cfg: pluginApi?.pluginSettings ?? ({})
  readonly property var defaults: pluginApi?.manifest?.metadata?.defaultSettings ?? ({})
  readonly property var widget: widgetSettings?.data ?? ({})

  property string valueMessage: widget.message ?? cfg.message ?? defaults.message

  spacing: root.theme.marginM

  Component.onCompleted: {
    Logger.d("HelloWorld", "Desktop Widget Settings UI loaded");
  }

  ColumnLayout {
    spacing: root.theme.marginM
    Layout.fillWidth: true

    NTextInput {
      tooltipApi: root.pluginApi
      Layout.fillWidth: true
      label: pluginApi?.tr("settings.message.label")
      description: pluginApi?.tr("settings.message.desc")
      placeholderText: pluginApi?.tr("settings.message.placeholder")
      text: root.valueMessage
      onTextEdited: {
        root.valueMessage = text;
        root.saveSettings({message: root.valueMessage});
      }
    }
  }

  function saveSettings(fields) {
    if (fields)
      settingsChanged(fields);
  }
}
