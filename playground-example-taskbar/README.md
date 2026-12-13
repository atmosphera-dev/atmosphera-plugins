# Taskbar

Install **Taskbar** through Settings -> Plugins, then add it in Settings -> Bar -> Widgets. Change filters, title and icon sizing, or pin visibility from the placed widget's gear. Pin, unpin, and drag pinned apps to reorder the shared Dock list.

Find **Taskbar** in QML Playground to edit `BarWidget.qml`. `Settings.qml` is the placement editor. The bar entry does not live-preview: its actions can focus or close real windows, update shared Dock pins, and launch applications. Edit and Apply are still available.

## Shell dependencies

- `CompositorService` supplies the window list, active workspaces and change signals; the widget calls `focusWindow`, `closeWindow` and `spawn`.
- `Settings.data.dock.pinnedApps` is the shared native list. The widget observes it and writes it only for pin, unpin and reorder. `Settings.data.appLauncher` supplies launch-prefix and terminal preferences. `Settings.data.colorSchemes.darkMode` selects the icon color role.
- Quickshell `DesktopEntries` supplies app metadata and actions. The installed widget can execute an action with its command.

GPL-3.0. Copied from [the built-in Taskbar and TaskbarSettings](https://github.com/atmosphera-dev/atmosphera/tree/09d120fea125a251c2807d994bbbb4cc7e8a46f0/Modules) in Atmosphera, with plugin-owned settings and host presentation routes.
