# Atmosphera Performance

Requires Atmosphera 0.14.0. Install **Atmosphera Performance** from Settings > Plugins.
In QML Playground, open `+` and search for **Atmosphera Performance**.
Entry files: `BarWidget.qml`, `Settings.qml`, `ControlCenterWidget.qml`.

Both entries change Atmosphera Performance Mode, so they are editable but do not live-preview.
After Apply, use the installed surface to see your changes.

## Shell services

| Service | Native behavior retained |
| --- | --- |
| `qs.Services.Power`: `PowerProfileService` | Read and toggle Atmosphera Performance Mode, with the built-in feedback. |

Adapted from [Atmosphera 0.14.0](https://github.com/atmosphera-dev/atmosphera/tree/6ce58cd6f1491c83d0d589909686ed8cb323fb6c). Each copied file names its source.
Copyright Atmosphera and Noctalia contributors; [GPL-3.0-only](../LICENSE).
