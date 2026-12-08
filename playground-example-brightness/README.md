# Brightness

Requires Atmosphera 0.14.0. Install **Brightness** from Settings > Plugins.
In QML Playground, open `+` and search for **Brightness**.
Entry files: `BarWidget.qml`, `Settings.qml`, `Panel.qml`.

The bar and panel change display brightness, so they are editable but do not live-preview. `BrightnessCard.qml` copies the slider card for Control Center composition; it is not a standalone shortcut.
After Apply, use the installed surface to see your changes.

## Shell services

| Service | Native behavior retained |
| --- | --- |
| `qs.Services.Hardware`: `BrightnessService` | Monitor discovery and brightness, scrolling, and monitor brightness setters. |
| `qs.Services.Compositor`: `CompositorService` | Read display scales for the per-output labels. |
| `qs.Services.UI`: `SettingsPanelService` | Open Settings > Display from the bar context menu. |

Adapted from [Atmosphera 0.14.0](https://github.com/atmosphera-dev/atmosphera/tree/6ce58cd6f1491c83d0d589909686ed8cb323fb6c). Each copied file names its source.
Copyright Atmosphera and Noctalia contributors; [GPL-3.0-only](../LICENSE).
