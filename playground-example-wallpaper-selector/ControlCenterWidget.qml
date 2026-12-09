// SPDX-License-Identifier: GPL-3.0-only
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.UI
import qs.Widgets

AtmoIconButtonHot {
  id: root
  required property var pluginApi
  property ShellScreen screen
  tooltipApi: root.pluginApi

  enabled: Settings.data.wallpaper.enabled
  icon: Icon.wallpaperSelector
  tooltipText: I18n.tr("wallpaper.panel.title")
  onClicked: root.pluginApi.togglePanel(screen)
  onRightClicked: WallpaperService.setRandomWallpaper()
}
