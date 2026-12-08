# Airplane Mode

Toggle Airplane Mode from Control Center. Install from Settings > Plugins. Placements: Control Center.

Editable entry files: `ControlCenterWidget.qml`. Playground keeps the source editable even when admission refuses live shell controls. Use the installed widget to exercise the real actions.

## Shell dependencies (0.14)

`Networking.NetworkService` (availability, state and coordinated radio toggle); `Networking.BluetoothService` (availability).

## Source

Adapted from Atmosphera `v0.14.0` (`6ce58cd6f1491c83d0d589909686ed8cb323fb6c`), GPL-3.0:

- `Modules/Panels/ControlCenter/Widgets/AirplaneMode.qml`
