# Keep Awake

Toggle the idle inhibitor and adjust its timeout. Install from Settings > Plugins. Placements: Bar, Control Center.

Editable entry files: `BarWidget.qml`, `ControlCenterWidget.qml`. Playground keeps the source editable even when admission refuses live shell controls. Use the installed widget to exercise the real actions.

## Shell dependencies (0.14)

`Power.IdleInhibitorService` (status, toggle and timeout adjustment).

## Source

Adapted from Atmosphera `v0.14.0` (`6ce58cd6f1491c83d0d589909686ed8cb323fb6c`), GPL-3.0:

- `Modules/Bar/Widgets/KeepAwake.qml`
- `Modules/Bar/Extras/BarPill.qml`
- `Modules/Bar/Extras/BarPillHorizontal.qml`
- `Modules/Bar/Extras/BarPillVertical.qml`
- `Modules/Panels/Settings/Bar/WidgetSettings/KeepAwakeSettings.qml`
- `Modules/Panels/ControlCenter/Widgets/KeepAwake.qml`
