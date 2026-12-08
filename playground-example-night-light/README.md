# Night Light

Cycle Night Light between Off, Automatic and Forced. Install from Settings > Plugins. Placements: Bar, Control Center.

Editable entry files: `BarWidget.qml`, `ControlCenterWidget.qml`. Playground keeps the source editable even when admission refuses live shell controls. Use the installed widget to exercise the real actions.

## Shell dependencies (0.14)

`System.ProgramCheckerService` (wlsunset availability); `UI.SettingsPanelService` (Display). Both controls write `Settings.data.nightLight.enabled` and `forced`.

## Source

Adapted from Atmosphera `v0.14.0` (`6ce58cd6f1491c83d0d589909686ed8cb323fb6c`), GPL-3.0:

- `Modules/Bar/Widgets/NightLight.qml`
- `Modules/Panels/Settings/Bar/WidgetSettings/NightLightSettings.qml`
- `Modules/Panels/ControlCenter/Widgets/NightLight.qml`
