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

  readonly property string valueHideMode: pluginApi.field("hideMode")?.value ?? widgetMetadata.hideMode
  readonly property bool valueShowAlbumArt: pluginApi.field("showAlbumArt")?.value ?? widgetMetadata.showAlbumArt
  readonly property bool valuePanelShowAlbumArt: pluginApi.field("panelShowAlbumArt")?.value ?? widgetMetadata.panelShowAlbumArt
  readonly property bool valueShowArtistFirst: pluginApi.field("showArtistFirst")?.value ?? widgetMetadata.showArtistFirst
  readonly property bool valueShowVisualizer: pluginApi.field("showVisualizer")?.value ?? widgetMetadata.showVisualizer
  readonly property string valueVisualizerType: pluginApi.field("visualizerType")?.value ?? widgetMetadata.visualizerType
  readonly property string valueScrollingMode: pluginApi.field("scrollingMode")?.value ?? widgetMetadata.scrollingMode
  readonly property int valueMaxWidth: (pluginApi.pluginSettings ?? widgetMetadata).maxWidth
  readonly property bool valueUseFixedWidth: pluginApi.field("useFixedWidth")?.value ?? widgetMetadata.useFixedWidth
  readonly property bool valueShowProgressRing: pluginApi.field("showProgressRing")?.value ?? widgetMetadata.showProgressRing
  readonly property bool valueCompactMode: pluginApi.field("compactMode")?.value ?? widgetMetadata.compactMode
  readonly property string valueTextColor: pluginApi.field("textColor")?.value ?? widgetMetadata.textColor

  function stageFields(fields) {
    for (const key of Object.keys(fields))
      pluginApi.field(key)?.set(fields[key]);
  }

  NComboBox {
    Layout.fillWidth: true
    label: I18n.tr("bar.taskbar.hide-mode-label")
    description: I18n.tr("bar.media-mini.hide-mode-description")
    model: [
      {
        "key": "visible",
        "name": I18n.tr("hide-modes.visible")
      },
      {
        "key": "hidden",
        "name": I18n.tr("hide-modes.hidden")
      },
      {
        "key": "transparent",
        "name": I18n.tr("hide-modes.transparent")
      },
      {
        "key": "idle",
        "name": I18n.tr("hide-modes.idle")
      }
    ]
    currentKey: root.valueHideMode
    onSelected: key => stageFields({hideMode: key})
    defaultValue: widgetMetadata.hideMode
  }

  NToggle {
    label: I18n.tr("bar.media-mini.show-album-art-label")
    description: I18n.tr("bar.media-mini.show-album-art-description")
    checked: valueShowAlbumArt
    onToggled: checked => stageFields({showAlbumArt: checked})
    defaultValue: widgetMetadata.showAlbumArt
  }

  NToggle {
    label: I18n.tr("bar.media-mini.show-artist-first-label")
    description: I18n.tr("bar.media-mini.show-artist-first-description")
    checked: valueShowArtistFirst
    onToggled: checked => stageFields({showArtistFirst: checked})
    defaultValue: widgetMetadata.showArtistFirst
  }

  NToggle {
    label: I18n.tr("bar.media-mini.show-visualizer-label")
    description: I18n.tr("bar.media-mini.show-visualizer-description")
    checked: valueShowVisualizer
    onToggled: checked => stageFields({showVisualizer: checked})
    defaultValue: widgetMetadata.showVisualizer
  }

  NComboBox {
    visible: valueShowVisualizer
    label: I18n.tr("bar.media-mini.visualizer-type-label")
    description: I18n.tr("bar.media-mini.visualizer-type-description")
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
    onSelected: key => stageFields({visualizerType: key})
    minimumWidth: 200
    defaultValue: widgetMetadata.visualizerType
  }

  NTextInput {
    id: widthInput
    Layout.fillWidth: true
    label: I18n.tr("bar.taskbar.max-width-label")
    description: I18n.tr("bar.media-mini.max-width-description")
    placeholderText: widgetMetadata.maxWidth
    text: valueMaxWidth
    onTextEdited: stageFields({maxWidth: parseInt(text) || widgetMetadata.maxWidth})
    defaultValue: String(widgetMetadata.maxWidth)
  }

  NToggle {
    label: I18n.tr("bar.media-mini.use-fixed-width-label")
    description: I18n.tr("bar.media-mini.use-fixed-width-description")
    checked: valueUseFixedWidth
    onToggled: checked => stageFields({useFixedWidth: checked})
    defaultValue: widgetMetadata.useFixedWidth
  }

  NToggle {
    label: I18n.tr("bar.media-mini.show-progress-ring-label")
    description: I18n.tr("bar.media-mini.show-progress-ring-description")
    checked: valueShowProgressRing
    onToggled: checked => stageFields({showProgressRing: checked})
    defaultValue: widgetMetadata.showProgressRing
  }

  NColorChoice {
    currentKey: valueTextColor
    onSelected: key => stageFields({textColor: key})
    defaultValue: widgetMetadata.textColor
  }

  NComboBox {
    label: I18n.tr("bar.media-mini.scrolling-mode-label")
    description: I18n.tr("bar.media-mini.scrolling-mode-description")
    model: [
      {
        "key": "always",
        "name": I18n.tr("options.scrolling-modes.always")
      },
      {
        "key": "hover",
        "name": I18n.tr("options.scrolling-modes.hover")
      },
      {
        "key": "never",
        "name": I18n.tr("options.scrolling-modes.never")
      }
    ]
    currentKey: valueScrollingMode
    onSelected: key => stageFields({scrollingMode: key})
    minimumWidth: 200
    defaultValue: widgetMetadata.scrollingMode
  }

  NDivider {
    Layout.fillWidth: true
    Layout.topMargin: root.theme.marginS
  }

  NLabel {
    label: I18n.tr("bar.media-mini.panel-section-label")
    description: I18n.tr("bar.media-mini.panel-section-description")
    labelColor: root.theme.mPrimary
  }

  NToggle {
    label: I18n.tr("bar.media-mini.show-album-art-label")
    description: I18n.tr("bar.media-mini.show-album-art-description")
    checked: valuePanelShowAlbumArt
    onToggled: checked => stageFields({panelShowAlbumArt: checked})
    defaultValue: widgetMetadata.panelShowAlbumArt
  }

  NToggle {
    label: I18n.tr("bar.media-mini.compact-mode-label")
    description: I18n.tr("bar.media-mini.compact-mode-description")
    checked: valueCompactMode
    onToggled: checked => stageFields({compactMode: checked})
    defaultValue: widgetMetadata.compactMode
  }
}
