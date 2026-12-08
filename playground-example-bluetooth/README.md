# Bluetooth

Bluetooth status and paired device controls. Install from Settings > Plugins. Placements: Bar, Control Center, Panel.

Editable entry files: `BarWidget.qml`, `ControlCenterWidget.qml`, `Panel.qml`. Playground keeps the source editable even when admission refuses live shell controls. Use the installed widget to exercise the real actions.

## Shell dependencies (0.14)

`Networking.NetworkService` (Airplane Mode guard); `Networking.BluetoothService` (radio, device state, connect/disconnect, device preferences and scan demand); `Hardware.BatteryService` (battery status); `UI.SettingsPanelService` (Connections > Bluetooth). The panel uses `Settings.data.network` for the shared view and auto-connect settings.

## Source

Adapted from Atmosphera `v0.14.0` (`6ce58cd6f1491c83d0d589909686ed8cb323fb6c`), GPL-3.0:

- `Modules/Bar/Widgets/Bluetooth.qml`
- `Modules/Bar/Extras/BarPill.qml`
- `Modules/Bar/Extras/BarPillHorizontal.qml`
- `Modules/Bar/Extras/BarPillVertical.qml`
- `Modules/Panels/Settings/Bar/WidgetSettings/BluetoothSettings.qml`
- `Modules/Panels/ControlCenter/Widgets/Bluetooth.qml`
- `Modules/Panels/Settings/Tabs/Connections/BluetoothSubTab.qml`
- `Modules/Panels/Bluetooth/BluetoothPanel.qml`
