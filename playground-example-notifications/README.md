# Notification History

Notification history, unread badge and Do Not Disturb. Install from Settings > Plugins. Placements: Bar, Control Center, Panel.

Editable entry files: `BarWidget.qml`, `ControlCenterWidget.qml`, `Panel.qml`. Playground keeps the source editable even when admission refuses live shell controls. Use the installed widget to exercise the real actions.

## Shell dependencies (0.14)

`System.NotificationService` (history, unread timestamp, Do Not Disturb, clear/remove, actions and sender focus); `UI.SettingsPanelService` (Notifications). The panel also reads shared notification and keyboard settings.

## Source

Adapted from Atmosphera `v0.14.0` (`6ce58cd6f1491c83d0d589909686ed8cb323fb6c`), GPL-3.0:

- `Modules/Bar/Widgets/NotificationHistory.qml`
- `Modules/Panels/Settings/Bar/WidgetSettings/NotificationHistorySettings.qml`
- `Modules/Panels/ControlCenter/Widgets/Notifications.qml`
- `Modules/Panels/NotificationHistory/NotificationHistoryPanel.qml`
