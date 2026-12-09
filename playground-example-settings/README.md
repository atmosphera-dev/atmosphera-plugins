# Settings

Place it on the bar. Left-click toggles shell Settings and the placement editor sets the icon color.

Entry files: `BarWidget.qml`, `Settings.qml`. The button is editable; Settings itself opens in the installed shell.

## Shell services

Uses `qs.Services.UI.SettingsPanelService.toggle` and reads `isWindowOpen`.

## Not yet in this copy

Only the bar button is copied. It opens the shell's own Settings window. The window is not copied because there is no plugin contract for mounting shell Settings.

The copy cannot position attached Settings relative to its button, or suppress the tooltip while the attached panel is open. The Settings service has no opener argument or attached-panel open-state projection.

## Source

Adapted from `Modules/Bar/Widgets/Settings.qml` and `Modules/Panels/Settings/Bar/WidgetSettings/SettingsSettings.qml` in Atmosphera at [`09d120fea`](https://github.com/atmosphera-dev/atmosphera/tree/09d120fea125a251c2807d994bbbb4cc7e8a46f0). GPL-3.0.
