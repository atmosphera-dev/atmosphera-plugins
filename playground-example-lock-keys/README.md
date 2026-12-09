# Lock Keys

Requires Atmosphera 0.14.0. Install **Lock Keys** from Settings > Plugins.
In QML Playground, open `+` and search for **Lock Keys**.
Entry files: `BarWidget.qml`, `Settings.qml`.

The bar registers for system lock-key polling, so it is editable but does not live-preview.
After Apply, use the installed surface to see your changes.

## Shell services

| Service | Native behavior retained |
| --- | --- |
| `qs.Services.Keyboard`: `LockKeysService` | Acquire and release polling demand and show the current lock states. |

Adapted from [Atmosphera 0.14.0](https://github.com/atmosphera-dev/atmosphera/tree/6ce58cd6f1491c83d0d589909686ed8cb323fb6c). Each copied file names its source.
Copyright Atmosphera and Noctalia contributors; [GPL-3.0-only](../LICENSE).
