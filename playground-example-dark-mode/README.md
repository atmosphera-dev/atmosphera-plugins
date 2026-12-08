# Dark Mode

Switch between light and dark appearance. Install from Settings > Plugins. Placements: Bar, Control Center.

Editable entry files: `BarWidget.qml`, `ControlCenterWidget.qml`. Playground keeps the source editable even when admission refuses live shell controls. Use the installed widget to exercise the real actions.

## Shell dependencies (0.14)

No direct `qs.Services` calls. Both controls write `Settings.data.colorSchemes.darkMode`.

## Source

Adapted from Atmosphera `v0.14.0` (`6ce58cd6f1491c83d0d589909686ed8cb323fb6c`), GPL-3.0:

- `Modules/Bar/Widgets/DarkMode.qml`
- `Modules/Panels/Settings/Bar/WidgetSettings/DarkModeSettings.qml`
- `Modules/Panels/ControlCenter/Widgets/DarkMode.qml`
