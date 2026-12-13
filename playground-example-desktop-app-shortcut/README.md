# Desktop App Shortcut

Place it on the desktop, then use its placement editor to pick the app, icon, and launch options.

Entry files: `DesktopWidget.qml`, `DesktopWidgetSettings.qml`. The shortcut launches a process in the installed shell; use the native desktop to test actual launches.

## Shell services

Uses `qs.Services.Theming.ThemeIcons`, `qs.Services.UI.DesktopWidgetRegistry` and `TerminalRegistry`, and `qs.Services.Compositor.CompositorService.spawn`. Keeps native desktop grid, padding, and tint policy from `Settings`.

## Not yet in this copy

The desktop context menu quick-add command still creates the native App Shortcut (including its immediate picker and cancel cleanup). Add the copy through Desktop Widgets settings instead.

## Source

Adapted from `Modules/DesktopWidgets/Widgets/DesktopAppShortcut.qml`, its native editor, and the desktop and viewport geometry helpers in Atmosphera at [`09d120fea`](https://github.com/atmosphera-dev/atmosphera/tree/09d120fea125a251c2807d994bbbb4cc7e8a46f0). GPL-3.0.
