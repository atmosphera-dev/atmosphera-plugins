# Active Window

Shows the focused application's title and icon on horizontal bars and its icon
on vertical bars. Add this copy through Settings > Bar > Widgets, or edit it in
QML Playground. If no window is focused, it hides by default.

Not yet in this copy: its bar context menu cannot open settings for the clicked
instance. Use that placement's gear in Settings > Bar > Widgets instead.

Based on Atmosphera's built-in Active Window (GPL-3.0). Reads the focus snapshot
from `qs.Services.Compositor.CompositorService` via `getFocusedWindow()` and
`getFocusedWindowTitle()`, and listens for active-window and window-list changes.
Uses the same Hyprland `Quickshell.Wayland.ToplevelManager` fallback and
`Settings.data.colorSchemes.darkMode` read for icon colorization. No service writes.
