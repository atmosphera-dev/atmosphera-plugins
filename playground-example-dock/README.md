# Dock

Install and enable **Dock** in Settings -> Plugins. Turn off the built-in Dock
to avoid showing two docks. The plugin is enabled independently, but reads the
same dock preferences and shares the native pin list with Workspace and Taskbar.
Use Settings -> Dock to change the edge, monitor, reveal, and appearance.

The plugin owns its Wayland windows through `Main.qml`. The QML Playground
picker does not list Main-only plugins, so Dock cannot be opened there yet.

Not yet in this copy: opening the gear editor for a particular built-in Launcher
bar placement, and matching a floating bar's margins or the edges of a framed
bar. The general Launcher and Dock Settings actions are separate. The live bar
placement API exposes the edge and thickness, not frame or floating geometry.

## Shell dependencies

- `Settings.data.dock` supplies the preferences and shared pin list. Pin, unpin,
  and drag reorder write `pinnedApps`. `Settings` also supplies launcher command
  preferences, launcher icon overrides, blur and color-mode preferences.
- `CompositorService` supplies window list notifications and launches terminal or
  custom application commands. `PowerProfileService` supplies performance mode.
- `DockGeometryService` receives this plugin's reveal-strip position.
  `SettingsPanelService` opens the general Dock and Launcher Settings tabs.
  `BarWidgetRegistry` supplies the Launcher icon defaults; `HostService` supplies
  the distro icon.
- Quickshell supplies Wayland toplevels, layer windows, popup windows and desktop
  entries. Launcher and tooltips use `pluginApi`.

GPL-3.0. Copied from [the built-in Dock](https://github.com/atmosphera-dev/atmosphera/tree/09d120fea125a251c2807d994bbbb4cc7e8a46f0/Modules/Dock) in Atmosphera.
