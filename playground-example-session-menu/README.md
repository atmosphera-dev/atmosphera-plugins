# Session Menu

Place it on the bar and click to open the copy. It reads the shell session menu configuration, including actions, presentation style, and countdown.

Entry files: `BarWidget.qml`, `Settings.qml`, `Panel.qml`. The installed panel invokes system session actions. Playground is for editing the source, not for testing shutdown or logout.

## Shell services

Uses `qs.Services.Compositor.CompositorService` for session actions and reads the `Settings` session menu and keybind configuration.

## Not yet in this copy

The host retains its panel-level shortcuts. In particular, the configured Escape shortcut can dismiss the panel rather than only canceling the countdown. Native panel-level navigation and shortcut priority cannot be overridden by a plugin panel.

## Source

Adapted from `Modules/Bar/Widgets/SessionMenu.qml`, `Modules/Panels/SessionMenu/SessionMenu.qml`, and `Modules/Panels/Settings/Bar/WidgetSettings/SessionMenuSettings.qml` in Atmosphera at [`09d120fea`](https://github.com/atmosphera-dev/atmosphera/tree/09d120fea125a251c2807d994bbbb4cc7e8a46f0). GPL-3.0.
