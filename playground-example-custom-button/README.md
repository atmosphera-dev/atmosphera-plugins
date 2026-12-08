# Custom Button

Place it on the bar or in Control Center. The bar pill can stream or poll command output and run click and wheel commands; the shortcut runs click commands and can select its icon by command exit status.

Entry files: `BarWidget.qml`, `Settings.qml`, `ControlCenterWidget.qml`. Both visual entries contain processes and remain editable rather than running inside the live preview.

## Shell services

Uses `qs.Services.Control.CustomButtonIPCService` to register mounted bar buttons. Runs commands through `Quickshell.Io.Process`.

## Not yet in this copy

The `cb` IPC command cannot find this copy while the bar button is unmounted. The native fallback only scans built-in bar rows for `CustomButton`.

## Source

Adapted from `Modules/Bar/Widgets/CustomButton.qml`, `Modules/Bar/Extras/BarPill*.qml`, `Modules/Panels/ControlCenter/Widgets/CustomButton.qml`, and both native `CustomButtonSettings.qml` editors in Atmosphera at [`09d120fea`](https://github.com/atmosphera-dev/atmosphera/tree/09d120fea125a251c2807d994bbbb4cc7e8a46f0). GPL-3.0.
