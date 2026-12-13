# Input Method

Requires Atmosphera 0.14.0. Install **Input Method** from Settings > Plugins.
In QML Playground, open `+` and search for **Input Method**.
Entry files: `BarWidget.qml`, `Settings.qml`.

The bar switches input methods and can cycle the keyboard layout, so it is editable but does not live-preview.
After Apply, use the installed surface to see your changes.

## Shell services

| Service | Native behavior retained |
| --- | --- |
| `qs.Services.Keyboard`: `KeyboardLayoutService` | Read the active layout name and code. |
| `qs.Services.Keyboard`: `InputMethodService` | Read input methods and flags, select a method, and toggle the IME. |
| `qs.Services.Compositor`: `CompositorService` | Cycle the fallback keyboard layout. |

Adapted from [Atmosphera 0.14.0](https://github.com/atmosphera-dev/atmosphera/tree/6ce58cd6f1491c83d0d589909686ed8cb323fb6c). Each copied file names its source.
Copyright Atmosphera and Noctalia contributors; [GPL-3.0-only](../LICENSE).
