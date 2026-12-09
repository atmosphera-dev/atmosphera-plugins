# Launcher

Place it on the bar. Left or middle click toggles the shell launcher. The placement settings configure the icon, distro logo, or image.

Entry files: `BarWidget.qml`, `Settings.qml`. The editable entry is the bar button; the launcher itself opens in the installed shell.

## Shell services

Uses `qs.Services.System.HostService.osLogo`; presentation uses `pluginApi.requestLauncher`.

## Not yet in this copy

Only the bar button is copied. It opens the shell's own launcher. The launcher window, including search, grid and list views, and providers, is not copied because plugins have no routes for launcher providers or sessions.

The right-click Launcher Settings action cannot toggle Settings on the Launcher tab: the service requires a native tab enum that plugins cannot use.

## Source

Adapted from `Modules/Bar/Widgets/Launcher.qml`, `Modules/Panels/Settings/Bar/WidgetSettings/LauncherSettings.qml`, and `Shaders/{frag,qsb}/appicon_colorize.*` in Atmosphera at [`09d120fea`](https://github.com/atmosphera-dev/atmosphera/tree/09d120fea125a251c2807d994bbbb4cc7e8a46f0). GPL-3.0.
