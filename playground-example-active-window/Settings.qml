// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera's built-in Active Window settings.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root
  required property var pluginApi
  readonly property var defaults: pluginApi.manifest.metadata.defaultSettings
  readonly property var values: pluginApi.pluginSettings ?? defaults
  spacing: pluginApi.theme.marginM

  component SettingToggle: NToggle {
    required property string fieldName
    Layout.fillWidth: true
    checked: root.values[fieldName]
    defaultValue: root.defaults[fieldName]
    onToggled: value => root.pluginApi.field(fieldName)?.set(value)
  }

  NComboBox {
    Layout.fillWidth: true
    label: I18n.tr("bar.taskbar.hide-mode-label")
    description: I18n.tr("bar.active-window.hide-mode-description")
    model: [
      { key: "visible", name: I18n.tr("hide-modes.visible") },
      { key: "hidden", name: I18n.tr("hide-modes.hidden") },
      { key: "transparent", name: I18n.tr("hide-modes.transparent") }
    ]
    currentKey: root.values.hideMode
    defaultValue: root.defaults.hideMode
    onSelected: key => root.pluginApi.field("hideMode")?.set(key)
  }

  NColorChoice {
    label: I18n.tr("common.select-color")
    currentKey: root.values.textColor
    defaultValue: root.defaults.textColor
    onSelected: key => root.pluginApi.field("textColor")?.set(key)
  }

  SettingToggle {
    fieldName: "showText"
    label: I18n.tr("bar.active-window.show-app-text-label")
    description: I18n.tr("bar.active-window.show-app-text-description")
  }

  SettingToggle {
    fieldName: "showIcon"
    label: I18n.tr("bar.active-window.show-app-icon-label")
    description: I18n.tr("bar.active-window.show-app-icon-description")
  }

  SettingToggle {
    fieldName: "colorizeIcons"
    visible: root.values.showIcon
    label: I18n.tr("bar.tray.colorize-icons-label")
    description: I18n.tr("bar.active-window.colorize-icons-description")
  }

  NTextInput {
    Layout.fillWidth: true
    label: I18n.tr("bar.taskbar.max-width-label")
    description: I18n.tr("bar.media-mini.max-width-description")
    placeholderText: String(root.defaults.maxWidth)
    text: String(root.values.maxWidth)
    defaultValue: String(root.defaults.maxWidth)
    onEditCommitted: root.pluginApi.field("maxWidth")?.set(Math.max(1, parseInt(text) || root.defaults.maxWidth))
  }

  SettingToggle {
    fieldName: "useFixedWidth"
    label: I18n.tr("bar.media-mini.use-fixed-width-label")
    description: I18n.tr("bar.media-mini.use-fixed-width-description")
  }

  NComboBox {
    label: I18n.tr("bar.media-mini.scrolling-mode-label")
    description: I18n.tr("bar.active-window.scrolling-mode-description")
    model: [
      { key: "always", name: I18n.tr("options.scrolling-modes.always") },
      { key: "hover", name: I18n.tr("options.scrolling-modes.hover") },
      { key: "never", name: I18n.tr("options.scrolling-modes.never") }
    ]
    currentKey: root.values.scrollingMode
    defaultValue: root.defaults.scrollingMode
    onSelected: key => root.pluginApi.field("scrollingMode")?.set(key)
    minimumWidth: 200
  }
}
