// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Media
import qs.Services.UI
import qs.Widgets

Item {
  id: root
  required property var pluginApi
  property ShellScreen screen
  property rect panelWorkArea
  readonly property var theme: pluginApi.theme
  readonly property bool isPanelOpen: !!screen && pluginApi.panelOpenScreen === screen
  signal opened()
  signal closed()

  onIsPanelOpenChanged: {
    if (isPanelOpen)
      opened();
    else
      closed();
  }

  function close() {
    pluginApi.closePanel(screen);
  }

  // Positioning
  readonly property string controlCenterPosition: Settings.data.controlCenter.position

  // Check if there's a bar on this screen
  readonly property bool hasBarOnScreen: {
    var monitors = Settings.data.bar.monitors || [];
    return monitors.length === 0 || monitors.includes(screen?.name);
  }

  // When position is "close_to_bar_button" but there's no bar, fall back to center
  readonly property bool shouldCenter: controlCenterPosition === "close_to_bar_button" && !hasBarOnScreen

  readonly property bool panelAnchorHorizontalCenter: shouldCenter || (controlCenterPosition !== "close_to_bar_button" && (controlCenterPosition.endsWith("_center") || controlCenterPosition === "center"))
  readonly property bool panelAnchorVerticalCenter: shouldCenter || controlCenterPosition === "center"
  readonly property bool panelAnchorLeft: !shouldCenter && controlCenterPosition !== "close_to_bar_button" && controlCenterPosition.endsWith("_left")
  readonly property bool panelAnchorRight: !shouldCenter && controlCenterPosition !== "close_to_bar_button" && controlCenterPosition.endsWith("_right")
  readonly property bool panelAnchorBottom: !shouldCenter && controlCenterPosition !== "close_to_bar_button" && controlCenterPosition.startsWith("bottom_")
  readonly property bool panelAnchorTop: !shouldCenter && controlCenterPosition !== "close_to_bar_button" && controlCenterPosition.startsWith("top_")

  readonly property real contentPreferredWidth: Math.round(440 * root.theme.uiScaleRatio)
  readonly property real contentPreferredHeight: {
    var height = 0;
    var count = 0;
    for (var i = 0; i < Settings.data.controlCenter.cards.length; i++) {
      const card = Settings.data.controlCenter.cards[i];
      if (!card.enabled || card.id === "shortcuts-card")
        continue;
      const contributes = (card.id !== "weather-card" || Settings.data.location.weatherEnabled);
      if (!contributes)
        continue;
      count++;
      switch (card.id) {
      case "profile-card":
        height += profileHeight;
        break;
      case "audio-card":
        height += audioHeight;
        break;
      case "brightness-card":
        height += brightnessHeight;
        break;
      case "weather-card":
        height += weatherHeight;
        break;
      case "media-sysmon-card":
        height += mediaSysMonHeight;
        break;
      default:
        break;
      }
    }
    return height + (count + 1) * root.theme.marginL;
  }

  readonly property int profileHeight: Math.round(64 * root.theme.uiScaleRatio)
  readonly property int audioHeight: Math.round(60 * root.theme.uiScaleRatio)
  readonly property int brightnessHeight: Math.round(60 * root.theme.uiScaleRatio)
  readonly property int mediaSysMonHeight: Math.round(260 * root.theme.uiScaleRatio)

  // We keep a dynamic weather height due to a more complex layout and font scaling
  property int weatherHeight: Math.round(210 * root.theme.uiScaleRatio)

  onOpened: {
    MediaService.autoSwitchingPaused = true;
  }

  onClosed: {
    MediaService.autoSwitchingPaused = false;
  }

  Item {
    id: panelContent
    anchors.fill: parent

    ColumnLayout {
      id: layout
      x: root.theme.marginL
      y: root.theme.marginL
      width: parent.width - root.theme.margin2L
      spacing: root.theme.marginL

      Repeater {
        model: Settings.store.listModel(["controlCenter", "cards"])
        Loader {
          required property var model
          active: model.enabled && model.id !== "shortcuts-card" && (model.id !== "weather-card" || Settings.data.location.weatherEnabled)
          visible: active
          Layout.fillWidth: true
          Layout.preferredHeight: {
            switch (model.id) {
            case "profile-card":
              return profileHeight;
            case "audio-card":
              return audioHeight;
            case "brightness-card":
              return brightnessHeight;
            case "weather-card":
              return weatherHeight;
            case "media-sysmon-card":
              return mediaSysMonHeight;
            default:
              return 0;
            }
          }
          sourceComponent: {
            switch (model.id) {
            case "profile-card":
              return profileCard;
            case "audio-card":
              return audioCard;
            case "brightness-card":
              return brightnessCard;
            case "weather-card":
              return weatherCard;
            case "media-sysmon-card":
              return mediaSysMonCard;
            }
          }
        }
      }
    }

    Component {
      id: profileCard
      ProfileCard {
        pluginApi: root.pluginApi
        closePanel: root.close
        openSessionMenu: item => {
          root.close();
          root.pluginApi.requestShellPanel(item, "sessionMenu", { action: "open", anchor: false });
        }
      }
    }


    Component {
      id: audioCard
      AudioCard {
        theme: root.theme
        tooltipApi: root.pluginApi
      }
    }

    Component {
      id: brightnessCard
      BrightnessCard {
        theme: root.theme
        tooltipApi: root.pluginApi
      }
    }

    Component {
      id: weatherCard
      WeatherCard {
        theme: root.theme
        Component.onCompleted: {
          root.weatherHeight = this.height;
        }
      }
    }

    Component {
      id: mediaSysMonCard
      RowLayout {
        spacing: root.theme.marginL

        // Media card
        MediaCard {
          theme: root.theme
          screen: root.screen
          Layout.fillWidth: true
          Layout.fillHeight: true
        }

        // System monitors combined in one card
        SystemMonitorCard {
          theme: root.theme
          Layout.preferredWidth: Math.round(root.theme.baseWidgetSize * 2.625)
          Layout.fillHeight: true
          tooltipApi: root.pluginApi
        }
      }
    }
  }
}
