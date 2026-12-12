# Workspace

Install **Workspace** through Settings -> Plugins, then add it in Settings -> Bar -> Widgets. Change workspace labels, app groups, colors and scroll behavior from the placed widget's gear.

Find **Workspace** in QML Playground to edit `BarWidget.qml` and `WorkspacePill.qml`. `Settings.qml` is the placement editor. The bar entry does not live-preview: its actions can switch real workspaces, focus or close windows, write Dock pins and launch desktop actions. Edit and Apply are still available.

## Known issues

- Hover-only app tiles can collapse while their context menu is open. The host does not expose the menu's open/dismiss lifecycle to plugins. Always-visible app tiles are unaffected by this collapse.
- Like the built-in, this copy uses the grouped app tile's model snapshot as its presentation identity. Comparing that snapshot by reference can stop the right-click Pin menu from opening. The copy keeps the binding until it can be fixed together with the shell.

## Shell dependencies

- `CompositorService` supplies window and workspace models, change signals and `getWindowsForWorkspace`. This widget calls `switchToWorkspace`, `focusWindow` and `closeWindow`.
- `Settings.data.dock.pinnedApps` is the shared native list; the widget reads and writes it for pin/unpin. `Settings.data.general.reverseScroll` supplies scroll direction; `Settings.data.ui.fontFixed` supplies the label font.
- Quickshell `DesktopEntries` supplies app metadata and actions. The installed widget can execute an action with its command.

GPL-3.0. Copied from [the built-in Workspace, WorkspacePill and WorkspaceSettings](https://github.com/atmosphera-dev/atmosphera/tree/09d120fea125a251c2807d994bbbb4cc7e8a46f0/Modules) in Atmosphera, with plugin-owned settings and host presentation routes.
