// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/Settings/Bar/WidgetSettings/NotificationHistorySettings.qml.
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
  readonly property var widgetData: pluginApi.pluginSettings ?? ({})
  readonly property var widgetMetadata: pluginApi.manifest.metadata.defaultSettings

  // Local state
  property bool valueShowUnreadBadge: widgetData.showUnreadBadge !== undefined ? widgetData.showUnreadBadge : widgetMetadata.showUnreadBadge
  property bool valueHideWhenZero: widgetData.hideWhenZero !== undefined ? widgetData.hideWhenZero : widgetMetadata.hideWhenZero
  property bool valueHideWhenZeroUnread: widgetData.hideWhenZeroUnread !== undefined ? widgetData.hideWhenZeroUnread : widgetMetadata.hideWhenZeroUnread
  property string valueUnreadBadgeColor: widgetData.unreadBadgeColor !== undefined ? widgetData.unreadBadgeColor : widgetMetadata.unreadBadgeColor
  property string valueIconColor: widgetData.iconColor !== undefined ? widgetData.iconColor : widgetMetadata.iconColor

  function saveSettings(fields) {
    for (const key of Object.keys(fields ?? {}))
      pluginApi.field(key)?.set(fields[key]);
  }

  NToggle {
    label: I18n.tr("bar.notification-history.show-unread-badge-label")
    description: I18n.tr("bar.notification-history.show-unread-badge-description")
    checked: valueShowUnreadBadge
    onToggled: checked => {
      valueShowUnreadBadge = checked;
      saveSettings({showUnreadBadge: valueShowUnreadBadge});
    }
    defaultValue: widgetMetadata.showUnreadBadge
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
    label: I18n.tr("bar.notification-history.unread-badge-color-label")
    description: I18n.tr("bar.notification-history.unread-badge-color-description")
    currentKey: valueUnreadBadgeColor
    onSelected: key => {
      valueUnreadBadgeColor = key;
      saveSettings({unreadBadgeColor: valueUnreadBadgeColor});
    }
    visible: valueShowUnreadBadge
    defaultValue: widgetMetadata.unreadBadgeColor
  }

  NToggle {
    label: I18n.tr("bar.notification-history.hide-widget-when-zero-label")
    description: I18n.tr("bar.notification-history.hide-widget-when-zero-description")
    checked: valueHideWhenZero
    onToggled: checked => {
      valueHideWhenZero = checked;
      saveSettings({hideWhenZero: valueHideWhenZero});
    }
    enabled: !valueHideWhenZeroUnread
    defaultValue: widgetMetadata.hideWhenZero
  }

  NToggle {
    label: I18n.tr("bar.notification-history.hide-widget-when-zero-unread-label")
    description: I18n.tr("bar.notification-history.hide-widget-when-zero-unread-description")
    checked: valueHideWhenZeroUnread
    onToggled: checked => {
      valueHideWhenZeroUnread = checked;
      saveSettings({hideWhenZeroUnread: valueHideWhenZeroUnread});
    }
    defaultValue: widgetMetadata.hideWhenZeroUnread
  }
}
