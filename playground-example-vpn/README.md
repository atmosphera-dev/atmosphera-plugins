# VPN

VPN status and profile controls. Install from Settings > Plugins. Placements: Bar.

Editable entry files: `BarWidget.qml`. Playground keeps the source editable even when admission refuses live shell controls. Use the installed widget to exercise the real actions.

## Shell dependencies (0.14)

`Networking.VPNService` (active, inactive and pending profiles and connect/disconnect by UUID).

## Source

Adapted from Atmosphera `v0.14.0` (`6ce58cd6f1491c83d0d589909686ed8cb323fb6c`), GPL-3.0:

- `Modules/Bar/Widgets/VPN.qml`
- `Modules/Bar/Extras/BarPill.qml`
- `Modules/Bar/Extras/BarPillHorizontal.qml`
- `Modules/Bar/Extras/BarPillVertical.qml`
- `Modules/Panels/Settings/Bar/WidgetSettings/VPNSettings.qml`
