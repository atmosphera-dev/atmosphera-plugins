# Wallpaper Selector

Place it on the bar or in Control Center. Open the copied selector to browse local and Wallhaven images, or use the shortcut action for a random wallpaper.

Entry files: `BarWidget.qml`, `Settings.qml`, `ControlCenterWidget.qml`, `Panel.qml`. The installed panel changes shell wallpaper state; use the real shell to test changes.

## Shell services

Uses `WallpaperService`, `WallhavenService`, `WallpaperProviderRegistry`, `ImageCacheService`, `AppThemeService`, and `ColorSchemeService` for the native wallpaper data and actions, and reads and writes the native wallpaper preferences in `Settings`.

## Not yet in this copy

The gear action for the native Wallpaper Settings tab is not available: the service requires a native tab enum with no plugin-visible mapping.

## Source

Adapted from `Modules/Bar/Widgets/WallpaperSelector.qml`, both Wallpaper panel files, the native wallpaper shortcut and bar editor, and the color picker and selection helpers in Atmosphera at [`09d120fea`](https://github.com/atmosphera-dev/atmosphera/tree/09d120fea125a251c2807d994bbbb4cc7e8a46f0). GPL-3.0.
