# Battery

Requires Atmosphera 0.14.0. Install **Battery** from Settings > Plugins.
In QML Playground, open `+` and search for **Battery**.
Entry files: `BarWidget.qml`, `Settings.qml`, `Panel.qml`.

The bar uses live battery data. The panel edits system power state, so it is editable but does not live-preview.
After Apply, use the installed surface to see your changes.

## Shell services

| Service | Native behavior retained |
| --- | --- |
| `qs.Services.Hardware`: `BatteryService` | Device model and battery presentation, status, health and time. |
| `qs.Services.Networking`: `BluetoothService` | Device icons for Bluetooth battery rows. |
| `qs.Services.Power`: `PowerProfileService` | Read profile labels and state, set a profile, and toggle Atmosphera Performance Mode from the panel. |

The panel slider uses the public Quickshell `PowerProfile` enum order
(`PowerSaver = 0`, `Balanced = 1`, `Performance = 2`), without an extra import grant.

Adapted from [Atmosphera 0.14.0](https://github.com/atmosphera-dev/atmosphera/tree/6ce58cd6f1491c83d0d589909686ed8cb323fb6c). Each copied file names its source.
Copyright Atmosphera and Noctalia contributors; [GPL-3.0-only](../LICENSE).
