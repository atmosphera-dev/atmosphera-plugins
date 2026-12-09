# Control Center

Place it on the bar and click to open the copied cards. Card order and visibility follow shell Control Center settings. Middle click or the context menu opens the shell launcher.

Entry files: `BarWidget.qml`, `Settings.qml`, `Panel.qml`. The installed panel controls system audio, brightness, and media; edit its source in Playground and exercise those actions in the installed shell.

## Shell services

Uses `qs.Services.Media.MediaService`, `AudioService`, `SpectrumService`, `qs.Services.Hardware.BrightnessService`, `qs.Services.Location.LocationService`, `qs.Services.System.HostService` and `SystemStatService`, and `WallpaperService`. Uses `pluginApi.requestLauncher` and `requestShellPanel` for native presentations.

## Not yet in this copy

The shell has no API to mount the configured mixed native/plugin Shortcuts card inside an editable panel. The General Settings actions in the bar menu and profile card also lack a supported tab route.

## Source

Adapted from `Modules/Bar/Widgets/ControlCenter.qml`, `Modules/Panels/ControlCenter/ControlCenterPanel.qml`, the associated bar editor and card QML in `Modules/Cards/`, and the icon and weather shaders in Atmosphera at [`09d120fea`](https://github.com/atmosphera-dev/atmosphera/tree/09d120fea125a251c2807d994bbbb4cc7e8a46f0). GPL-3.0.
