# Wallhaven

Browse Wallhaven in Atmosphera's Wallpaper Selector. Choose **Wallhaven** in
the source menu, type in the header to search, and use the page controls to
browse more results. Choose a thumbnail to download `wallhaven-<id>.<ext>`
to your wallpaper folder and set it on the destination selected in the shell.

The source gear opens the Wallhaven filters. The default content filter is SFW.
You can set a Wallhaven API key there; `ATMOSPHERA_WALLHAVEN_API_KEY`, if set,
takes precedence. The plugin sends search terms, selected filters, and a key
if configured to `wallhaven.cc`. It loads previews and downloads images from
Wallhaven's image hosts.

When upgrading from the built-in Wallhaven, Atmosphera imports the old saved
filters on installation without overwriting settings already set in the plugin.
The header supplies the active search term; the imported legacy query is not
used to overwrite it. Previously downloaded wallpapers stay available in
Local Disk whether or not you install Wallhaven.
