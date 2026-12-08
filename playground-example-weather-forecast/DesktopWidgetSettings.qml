// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/Settings/DesktopWidgets/WidgetSettings/WeatherSettings.qml.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root
  spacing: pluginApi.theme.marginM

  required property var pluginApi
  property var widgetSettings: null
  readonly property var widgetData: widgetSettings?.data ?? ({})
  readonly property var widgetMetadata: pluginApi.manifest.metadata.defaultSettings

  signal settingsChanged(var settings)

  readonly property bool valueShowBackground: widgetData.showBackground ?? widgetMetadata.showBackground
  readonly property bool valueRoundedCorners: widgetData.roundedCorners ?? widgetMetadata.roundedCorners

  NToggle {
    Layout.fillWidth: true
    label: I18n.tr("panels.desktop-widgets.clock-show-background-label")
    description: I18n.tr("panels.desktop-widgets.weather-show-background-description")
    checked: valueShowBackground
    onToggled: checked => root.settingsChanged({showBackground: checked})
    defaultValue: widgetMetadata.showBackground
  }

  NToggle {
    Layout.fillWidth: true
    visible: valueShowBackground
    label: I18n.tr("panels.desktop-widgets.clock-rounded-corners-label")
    description: I18n.tr("panels.desktop-widgets.clock-rounded-corners-description")
    checked: valueRoundedCorners
    onToggled: checked => root.settingsChanged({roundedCorners: checked})
    defaultValue: widgetMetadata.roundedCorners
  }
}
