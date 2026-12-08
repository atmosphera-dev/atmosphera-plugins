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

  required property var pluginApi
  property var widgetSettings: null
  readonly property var widgetData: widgetSettings?.data ?? ({})
  readonly property var widgetMetadata: pluginApi.manifest.metadata.defaultSettings

  signal settingsChanged(var settings)

  property int valueWidth: widgetData.desktopWidth !== undefined ? widgetData.desktopWidth : widgetMetadata.desktopWidth
  property int valueHeight: widgetData.height !== undefined ? widgetData.height : widgetMetadata.height
  property string valueVisualizerType: widgetData.visualizerType !== undefined ? widgetData.visualizerType : widgetMetadata.visualizerType
  property string valueColorName: widgetData.desktopColorName !== undefined ? widgetData.desktopColorName : widgetMetadata.desktopColorName
  property bool valueHideWhenIdle: widgetData.desktopHideWhenIdle !== undefined ? widgetData.desktopHideWhenIdle : widgetMetadata.desktopHideWhenIdle
  property bool valueShowBackground: widgetData.showBackground !== undefined ? widgetData.showBackground : widgetMetadata.showBackground
  property bool valueRoundedCorners: widgetData.roundedCorners !== undefined ? widgetData.roundedCorners : widgetMetadata.roundedCorners

  function saveSettings(fields) {
    if (fields)
      settingsChanged(fields);
    else {
      widthInput.commitEdit();
      heightInput.commitEdit();
    }
  }

  NTextInput {
    id: widthInput
    Layout.fillWidth: true
    label: I18n.tr("common.desktopWidth")
    description: I18n.tr("bar.audio-visualizer.desktopWidth-description")
    text: String(valueWidth)
    placeholderText: I18n.tr("placeholders.enter-width-pixels")
    inputMethodHints: Qt.ImhDigitsOnly
    onEditCommitted: {
      const parsed = parseInt(text);
      if (!isNaN(parsed) && parsed > 0) {
        valueWidth = parsed;
        saveSettings({desktopWidth: valueWidth});
      } else {
        text = String(valueWidth);
      }
    }
    defaultValue: String(widgetMetadata.desktopWidth)
  }

  NTextInput {
    id: heightInput
    Layout.fillWidth: true
    label: I18n.tr("common.height")
    description: I18n.tr("bar.audio-visualizer.height-description")
    text: String(valueHeight)
    placeholderText: I18n.tr("placeholders.enter-width-pixels")
    inputMethodHints: Qt.ImhDigitsOnly
    onEditCommitted: {
      const parsed = parseInt(text);
      if (!isNaN(parsed) && parsed > 0) {
        valueHeight = parsed;
        saveSettings({height: valueHeight});
      } else {
        text = String(valueHeight);
      }
    }
    defaultValue: String(widgetMetadata.height)
  }

  NComboBox {
    Layout.fillWidth: true
    label: I18n.tr("panels.audio.visualizer-type-label")
    description: I18n.tr("panels.desktop-widgets.media-player-visualizer-type-description")
    model: [
      {
        "key": "linear",
        "name": I18n.tr("options.visualizer-types.linear")
      },
      {
        "key": "mirrored",
        "name": I18n.tr("options.visualizer-types.mirrored")
      },
      {
        "key": "wave",
        "name": I18n.tr("options.visualizer-types.wave")
      }
    ]
    currentKey: valueVisualizerType
    onSelected: key => {
      valueVisualizerType = key;
      saveSettings({visualizerType: valueVisualizerType});
    }
    defaultValue: widgetMetadata.visualizerType
  }

  NColorChoice {
    Layout.fillWidth: true
    label: I18n.tr("bar.audio-visualizer.color-name-label")
    description: I18n.tr("bar.audio-visualizer.color-name-description")
    currentKey: valueColorName
    onSelected: key => {
      valueColorName = key;
      saveSettings({desktopColorName: valueColorName});
    }
    defaultValue: widgetMetadata.desktopColorName
  }

  NToggle {
    Layout.fillWidth: true
    label: I18n.tr("bar.audio-visualizer.hide-when-idle-label")
    description: I18n.tr("bar.audio-visualizer.hide-when-idle-description")
    checked: valueHideWhenIdle
    onToggled: checked => {
      valueHideWhenIdle = checked;
      saveSettings({desktopHideWhenIdle: valueHideWhenIdle});
    }
    defaultValue: widgetMetadata.desktopHideWhenIdle
  }

  NDivider {
    Layout.fillWidth: true
  }

  NToggle {
    Layout.fillWidth: true
    label: I18n.tr("panels.desktop-widgets.clock-show-background-label")
    description: I18n.tr("panels.desktop-widgets.media-player-show-background-description")
    checked: valueShowBackground
    onToggled: checked => {
      valueShowBackground = checked;
      saveSettings({showBackground: valueShowBackground});
    }
    defaultValue: widgetMetadata.showBackground
  }

  NToggle {
    Layout.fillWidth: true
    visible: valueShowBackground
    label: I18n.tr("panels.desktop-widgets.clock-rounded-corners-label")
    description: I18n.tr("panels.desktop-widgets.media-player-rounded-corners-description")
    checked: valueRoundedCorners
    onToggled: checked => {
      valueRoundedCorners = checked;
      saveSettings({roundedCorners: valueRoundedCorners});
    }
    defaultValue: widgetMetadata.roundedCorners
  }
}
