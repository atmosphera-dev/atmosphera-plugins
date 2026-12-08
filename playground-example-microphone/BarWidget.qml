// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls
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

  // Used to avoid opening the pill on Quickshell startup
  property bool firstInputVolumeReceived: false
  property int wheelAccumulator: 0

  implicitWidth: pill.width
  implicitHeight: pill.height

  // Connection used to open the pill when input volume changes
  Connections {
    target: AudioService.source?.audio ? AudioService.source?.audio : null
    function onVolumeChanged() {
      // Logger.i("Bar:Microphone", "onInputVolumeChanged")
      if (!firstInputVolumeReceived) {
        // Ignore the first volume change
        firstInputVolumeReceived = true;
      } else {
        // If a tooltip is visible while we show the pill
        // hide it so it doesn't overlap the volume slider.
        pill.hideTooltip();
        pill.show();
        externalHideTimer.restart();
      }
    }
  }

  // Connection used to open the pill when input mute state changes
  Connections {
    target: AudioService.source?.audio ? AudioService.source?.audio : null
    function onMutedChanged() {
      // Logger.i("Bar:Microphone", "onInputMutedChanged")
      if (!firstInputVolumeReceived) {
        // Ignore the first mute change
        firstInputVolumeReceived = true;
      } else {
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
      "icon": AudioService.inputMuted ? "microphone-off" : "microphone"
    },
    {
      "label": I18n.tr("actions.run-custom-command"),
      "id": "custom-command",
      "icon": "adjustments"
    },
    ], action => {
      if (action === "toggle-mute") {
        AudioService.setInputMuted(!AudioService.inputMuted);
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
    icon: AudioService.getInputIcon()
    autoHide: false // Important to be false so we can hover as long as we want
    text: {
      const maxVolume = Settings.data.audio.volumeOverdrive ? 1.5 : 1.0;
      const displayVolume = Math.min(maxVolume, AudioService.inputVolume);
      return Math.round(displayVolume * 100);
    }
    suffix: "%"
    forceOpen: displayMode === "alwaysShow"
    forceClose: displayMode === "alwaysHide"
    tooltipText: {
      const nick = AudioService.source?.nickname ?? "";
      const volumeText = I18n.tr("tooltips.microphone-volume-at", {
                                   "volume": (() => {
                                     const maxVolume = Settings.data.audio.volumeOverdrive ? 1.5 : 1.0;
                                     const displayVolume = Math.min(maxVolume, AudioService.inputVolume);
                                     return Math.round(displayVolume * 100);
                                   })()
                                 });
      return nick ? volumeText + "\n" + nick : volumeText;
    }

    onWheel: function (delta) {
      // As soon as we start scrolling to adjust volume, hide the tooltip
      pill.hideTooltip();

      wheelAccumulator += delta;
      if (wheelAccumulator >= 120) {
        wheelAccumulator = 0;
        AudioService.setInputVolume(AudioService.inputVolume + AudioService.stepVolume);
      } else if (wheelAccumulator <= -120) {
        wheelAccumulator = 0;
        AudioService.setInputVolume(AudioService.inputVolume - AudioService.stepVolume);
      }
    }
    onRightClicked: {
      root.openWidgetMenu(pill);
    }
    onMiddleClicked: {
      Quickshell.execDetached(["sh", "-c", middleClickCommand]);
    }
  }
}
