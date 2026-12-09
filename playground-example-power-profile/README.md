# Power Profile

Requires Atmosphera 0.14.0. Install **Power Profile** from Settings > Plugins.
In QML Playground, open `+` and search for **Power Profile**.
Entry files: `BarWidget.qml`, `Settings.qml`, `ControlCenterWidget.qml`.

Both entries switch the system power profile, so they are editable but do not live-preview.
After Apply, use the installed surface to see your changes.

## Shell services

| Service | Native behavior retained |
| --- | --- |
| `qs.Services.Power`: `PowerProfileService` | Read profile availability, state, label and icon; cycle the system profile with the built-in feedback. |

Adapted from [Atmosphera 0.14.0](https://github.com/atmosphera-dev/atmosphera/tree/6ce58cd6f1491c83d0d589909686ed8cb323fb6c). Each copied file names its source.
Copyright Atmosphera and Noctalia contributors; [GPL-3.0-only](../LICENSE).
