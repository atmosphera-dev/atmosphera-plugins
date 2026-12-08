# System Monitor

Requires Atmosphera 0.14.1. Install **System Monitor** from Settings > Plugins.
In QML Playground, open `+` and search for **System Monitor**.
Entry files: `BarWidget.qml`, `Settings.qml`, `Panel.qml`, `DesktopWidget.qml`, `DesktopWidgetSettings.qml`.

The bar, panel and desktop widget register for system sampling. The bar can also start a configured monitor command. All three are editable but do not live-preview. `SystemMonitorCard.qml` copies the Control Center summary for composition; it is not a standalone shortcut.
After Apply, use the installed surface to see your changes.

## Shell services

| Service | Native behavior retained |
| --- | --- |
| `qs.Services.System`: `SystemStatService` | Acquire/release sampling demand; read and format stats, histories and severity colors. |
| `qs.Services.UI`: `SettingsPanelService` | Open Settings > System when no external monitor command is configured. |

Adapted from [Atmosphera 0.14.0](https://github.com/atmosphera-dev/atmosphera/tree/6ce58cd6f1491c83d0d589909686ed8cb323fb6c). Each copied file names its source.
Copyright Atmosphera and Noctalia contributors; [GPL-3.0-only](../LICENSE).
