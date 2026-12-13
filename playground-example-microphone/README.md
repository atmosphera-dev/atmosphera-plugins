# Microphone

Install from Settings -> Plugins, then place the bar widget or add it in QML Playground.

Adapted from Atmosphera v0.14.0 (`6ce58cd6f1491c83d0d589909686ed8cb323fb6c`), GPL-3.0-only.

`BarWidget.qml` uses `AudioService` for the input icon, device nickname, level,
step and mute, and to write the input level and mute. `BarSettings.qml` edits
the placed widget's appearance and mixer command. The bar runs the configured
mixer command and changes input state, so it is editable but not live-previewed.

Not yet in this copy: left-click to open Audio, and suppressing this widget's
tooltip while Audio is open. The bar has no supported route to another
plugin's panel. Volume supplies the only Audio panel copy.
