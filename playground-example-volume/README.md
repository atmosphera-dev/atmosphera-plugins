# Volume

Install from Settings -> Plugins, then place the bar widget or add it in QML Playground.

Adapted from Atmosphera v0.14.0 (`6ce58cd6f1491c83d0d589909686ed8cb323fb6c`), GPL-3.0-only.

Left-click the bar to toggle its Audio panel. The copy includes the Audio card
for Control Center, the mixer and device/stream controls in `Panel.qml`, and
per-placement preferences in `BarSettings.qml`. `AudioService` provides
input/output levels, devices, mute and icons, the tracked app streams, and
writes for levels, mute and device selection. It also suppresses duplicate
OSD while changing levels from the panel. The controls change system state;
the bar can also run a configured mixer command. These are native actions,
not live Playground interactions.
