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

  property bool valueShowBackground: widgetData.showBackground !== undefined ? widgetData.showBackground : widgetMetadata.showBackground
  property string valueVisualizerType: widgetData.desktopVisualizerType ? widgetData.desktopVisualizerType : widgetMetadata.desktopVisualizerType
  property string valueHideMode: widgetData.desktopHideMode !== undefined ? widgetData.desktopHideMode : widgetMetadata.desktopHideMode
  property bool valueShowButtons: widgetData.showButtons !== undefined ? widgetData.showButtons : widgetMetadata.showButtons
  property bool valueShowAlbumArt: widgetData.desktopShowAlbumArt !== undefined ? widgetData.desktopShowAlbumArt : widgetMetadata.desktopShowAlbumArt
  property bool valueShowVisualizer: widgetData.desktopShowVisualizer !== undefined ? widgetData.desktopShowVisualizer : widgetMetadata.desktopShowVisualizer
  property bool valueRoundedCorners: widgetData.roundedCorners !== undefined ? widgetData.roundedCorners : widgetMetadata.roundedCorners

  function saveSettings(fields) {
    if (fields)
      settingsChanged(fields);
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
    label: I18n.tr("panels.desktop-widgets.clock-rounded-corners-label")
    description: I18n.tr("panels.desktop-widgets.media-player-rounded-corners-description")
    checked: valueRoundedCorners
    onToggled: checked => {
      valueRoundedCorners = checked;
      saveSettings({roundedCorners: valueRoundedCorners});
    }
    defaultValue: widgetMetadata.roundedCorners
  }

  NToggle {
    Layout.fillWidth: true
    label: I18n.tr("panels.desktop-widgets.media-player-show-album-art-label")
    description: I18n.tr("panels.desktop-widgets.media-player-show-album-art-description")
    checked: valueShowAlbumArt
    onToggled: checked => {
      valueShowAlbumArt = checked;
      saveSettings({desktopShowAlbumArt: valueShowAlbumArt});
    }
    defaultValue: widgetMetadata.desktopShowAlbumArt
  }

  NToggle {
    Layout.fillWidth: true
    label: I18n.tr("bar.media-mini.show-visualizer-label")
    description: I18n.tr("panels.desktop-widgets.media-player-show-visualizer-description")
    checked: valueShowVisualizer
    onToggled: checked => {
      valueShowVisualizer = checked;
      saveSettings({desktopShowVisualizer: valueShowVisualizer});
    }
    defaultValue: widgetMetadata.desktopShowVisualizer
  }

  NToggle {
    Layout.fillWidth: true
    label: I18n.tr("panels.desktop-widgets.media-player-show-buttons-label")
    description: I18n.tr("panels.desktop-widgets.media-player-show-buttons-description")
    checked: valueShowButtons
    onToggled: checked => {
      valueShowButtons = checked;
      saveSettings({showButtons: valueShowButtons});
    }
    defaultValue: widgetMetadata.showButtons
  }

  NComboBox {
    Layout.fillWidth: true
    label: I18n.tr("panels.audio.visualizer-type-label")
    description: I18n.tr("panels.desktop-widgets.media-player-visualizer-type-description")
    enabled: valueShowVisualizer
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
      saveSettings({desktopVisualizerType: valueVisualizerType});
    }
    defaultValue: widgetMetadata.desktopVisualizerType
  }

  NComboBox {
    Layout.fillWidth: true
    label: I18n.tr("bar.taskbar.hide-mode-label")
    description: I18n.tr("bar.media-mini.hide-mode-description")
    model: [
      {
        "key": "hidden",
        "name": I18n.tr("hide-modes.hidden")
      },
      {
        "key": "idle",
        "name": I18n.tr("hide-modes.idle")
      },
      {
        "key": "visible",
        "name": I18n.tr("hide-modes.visible")
      }
    ]
    currentKey: valueHideMode
    onSelected: key => {
      valueHideMode = key;
      saveSettings({desktopHideMode: valueHideMode});
    }
    defaultValue: widgetMetadata.desktopHideMode
  }
}
