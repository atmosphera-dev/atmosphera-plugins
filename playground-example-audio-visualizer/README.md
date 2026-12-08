# Audio Visualizer

Install from Settings -> Plugins, then place the bar widget or add it in QML Playground.

Adapted from Atmosphera v0.14.0 (`6ce58cd6f1491c83d0d589909686ed8cb323fb6c`), GPL-3.0-only.

Place the bar or desktop copy. Their settings are in `BarSettings.qml` and
`DesktopWidgetSettings.qml`. `SpectrumService` registers and releases each
visible consumer and supplies its live bands; `MediaService.isPlaying` drives
optional idle hiding. The bar changes the shared Audio visualizer type.
Spectrum registration and that setting write require native mounting.
