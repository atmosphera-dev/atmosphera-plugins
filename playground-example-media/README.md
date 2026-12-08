# Media

Install from Settings -> Plugins, then place the bar widget or add it in QML Playground.

Adapted from Atmosphera v0.14.0 (`6ce58cd6f1491c83d0d589909686ed8cb323fb6c`), GPL-3.0-only.

Place the bar, desktop or Control Center copy. Left-click the bar to toggle
its Media panel; the bar and desktop have their own settings. `MediaService`
provides player, art, track, transport and seek state and handles player
selection, transport and seeking. `SpectrumService` supplies and tracks
visible spectrum consumers. The card follows `WallpaperService`'s effective
wallpaper and solid-color path classification. These actions write shell or
player state, so edit their QML in Playground and try it in a native placement.
