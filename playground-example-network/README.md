# Network

Network status and Wi-Fi and Ethernet controls. Install from Settings > Plugins. Placements: Bar, Control Center, Panel.

Editable entry files: `BarWidget.qml`, `ControlCenterWidget.qml`, `Panel.qml`. Playground keeps the source editable even when admission refuses live shell controls. Use the installed widget to exercise the real actions.

## Shell dependencies (0.14)

`Networking.NetworkService` (status, radio, scans, details, interface selection, errors and connect/disconnect); `System.SystemStatService` (sampling and network stats); `UI.SettingsPanelService` (Connections > Wi-Fi). The panel uses the shared `Settings.data.network` view preferences and `wl-copy`.

## Source

Adapted from Atmosphera `v0.14.0` (`6ce58cd6f1491c83d0d589909686ed8cb323fb6c`), GPL-3.0:

- `Modules/Bar/Widgets/Network.qml`
- `Modules/Bar/Extras/BarPill.qml`
- `Modules/Bar/Extras/BarPillHorizontal.qml`
- `Modules/Bar/Extras/BarPillVertical.qml`
- `Modules/Panels/Settings/Bar/WidgetSettings/NetworkSettings.qml`
- `Modules/Panels/ControlCenter/Widgets/Network.qml`
- `Modules/Panels/Settings/Tabs/Connections/WifiSubTab.qml`
- `Modules/Panels/Network/NetworkPanel.qml`
