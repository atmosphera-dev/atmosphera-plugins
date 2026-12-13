// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Services.Media
import qs.Services.UI
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property ShellScreen screen
  required property var pluginApi

  readonly property var layout: pluginApi?.layoutFor(root)

  readonly property var widgetSettings: pluginApi.pluginSettings ?? ({})
  readonly property var widgetMetadata: pluginApi.manifest.metadata.defaultSettings

  readonly property string barPosition: layout?.barPosition ?? "none"
  readonly property bool isBarVertical: layout?.barIsVertical ?? false
  readonly property string displayMode: (widgetSettings.displayMode !== undefined) ? widgetSettings.displayMode : widgetMetadata.displayMode
  readonly property string middleClickCommand: (widgetSettings.middleClickCommand !== undefined) ? widgetSettings.middleClickCommand : widgetMetadata.middleClickCommand
  readonly property string iconColorKey: widgetSettings.iconColor !== undefined ? widgetSettings.iconColor : widgetMetadata.iconColor
  readonly property string textColorKey: widgetSettings.textColor !== undefined ? widgetSettings.textColor : widgetMetadata.textColor
  readonly property bool reverseScroll: Settings.data.general.reverseScroll

  // Used to avoid opening the pill on Quickshell startup
  property bool firstVolumeReceived: false
  property int wheelAccumulator: 0

  implicitWidth: pill.width
  implicitHeight: pill.height

  // Connection used to open the pill when volume changes
  Connections {
    target: AudioService
    function onVolumeChanged() {
      // Logger.i("Bar:Volume", "onVolumeChanged")
      if (!firstVolumeReceived) {
        // Ignore the first volume change
        firstVolumeReceived = true;
      } else {
        // Hide any tooltip while the pill is visible / being updated
        pill.hideTooltip();
        pill.show();
        externalHideTimer.restart();
      }
    }

    function onMutedChanged() {
      if (!firstVolumeReceived) {
        firstVolumeReceived = true;
      } else {
        pill.hideTooltip();
        pill.show();
        externalHideTimer.restart();
      }
    }

    function onVolumeAtMaximum() {
      if (!firstVolumeReceived) {
        firstVolumeReceived = true;
      } else {
        // Hide any tooltip while the pill is visible / being updated
        pill.hideTooltip();
        pill.show();
        externalHideTimer.restart();
      }
    }

    function onVolumeAtMinimum() {
      if (!firstVolumeReceived) {
        firstVolumeReceived = true;
      } else {
        // Hide any tooltip while the pill is visible / being updated
        pill.hideTooltip();
        pill.show();
        externalHideTimer.restart();
      }
    }
  }

  Timer {
    id: externalHideTimer
    running: false
    interval: 1500
    onTriggered: {
      pill.hide();
    }
  }

  function openWidgetMenu(item) {
    root.pluginApi?.showContextMenu(item, () => [
    {
      "label": I18n.tr("actions.toggle-mute"),
      "id": "toggle-mute",
      "icon": AudioService.muted ? "volume-off" : "volume"
    },
    {
      "label": I18n.tr("actions.run-custom-command"),
      "id": "custom-command",
      "icon": "adjustments"
    },
    ], action => {
      if (action === "toggle-mute") {
        AudioService.setOutputMuted(!AudioService.muted);
      } else if (action === "custom-command") {
        Quickshell.execDetached(["sh", "-c", middleClickCommand]);
      }
    });
  }

  BarPill {
    theme: root.theme
    id: pill
    barLayout: root.layout
    tooltipApi: root.pluginApi

    screen: root.screen
    oppositeDirection: root.layout?.pillOppositeDirection ?? false
    customIconColor: root.pluginApi.theme.resolveColorKeyOptional(root.iconColorKey)
    customTextColor: root.pluginApi.theme.resolveColorKeyOptional(root.textColorKey)
    icon: AudioService.getOutputIcon()
    autoHide: false // Important to be false so we can hover as long as we want
    text: {
      const maxVolume = Settings.data.audio.volumeOverdrive ? 1.5 : 1.0;
      const displayVolume = Math.min(maxVolume, AudioService.volume);
      return Math.round(displayVolume * 100);
    }
    suffix: "%"
    forceOpen: displayMode === "alwaysShow"
    forceClose: displayMode === "alwaysHide"
    tooltipText: {
      if (root.pluginApi.panelOpenScreen === root.screen) {
        return "";
      } else {
        const nick = AudioService.sink?.nickname ?? "";
        const volumeText = I18n.tr("tooltips.volume-at", {
                                     "volume": (() => {
                                       const maxVolume = Settings.data.audio.volumeOverdrive ? 1.5 : 1.0;
                                       const displayVolume = Math.min(maxVolume, AudioService.volume);
                                       return Math.round(displayVolume * 100);
                                     })()
                                   });
        return nick ? volumeText + "\n" + nick : volumeText;
      }
    }

    onWheel: function (delta) {
      // Hide tooltip as soon as the user starts scrolling to adjust volume
      pill.hideTooltip();

      if (root.reverseScroll)
        delta *= -1;

      wheelAccumulator += delta;
      if (wheelAccumulator >= 120) {
        wheelAccumulator = 0;
        AudioService.increaseVolume();
      } else if (wheelAccumulator <= -120) {
        wheelAccumulator = 0;
        AudioService.decreaseVolume();
      }
    }
    onClicked: {
      root.pluginApi.togglePanel(root.screen, pill);
    }
    onRightClicked: {
      root.openWidgetMenu(pill);
    }
    onMiddleClicked: {
      Quickshell.execDetached(["sh", "-c", middleClickCommand]);
    }
  }
}
