// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls
import Quickshell
import qs.Commons
import qs.Services.Media
import qs.Services.UI
import qs.Widgets
import qs.Widgets.AudioSpectrum

Item {
  id: root

  property ShellScreen screen
  required property var pluginApi

  readonly property var layout: pluginApi?.layoutFor(root)
  readonly property string barPosition: layout?.barPosition ?? "none"
  readonly property bool isVerticalBar: layout?.barIsVertical ?? false
  readonly property real capsuleHeight: layout?.capsuleHeight ?? 0

  readonly property var widgetSettings: pluginApi.pluginSettings ?? ({})
  readonly property var widgetMetadata: pluginApi.manifest.metadata.defaultSettings

  // Resolve settings: try user settings or defaults from BarWidgetRegistry
  readonly property int visualizerWidth: widgetSettings.width !== undefined ? widgetSettings.width : widgetMetadata.width
  readonly property bool hideWhenIdle: widgetSettings.hideWhenIdle !== undefined ? widgetSettings.hideWhenIdle : widgetMetadata.hideWhenIdle
  readonly property string colorName: widgetSettings.colorName !== undefined ? widgetSettings.colorName : widgetMetadata.colorName

  readonly property color fillColor: root.pluginApi.theme.resolveColorKey(colorName)

  readonly property bool shouldShow: (currentVisualizerType !== "" && currentVisualizerType !== "none") && (!hideWhenIdle || MediaService.isPlaying)

  // Register/unregister with SpectrumService based on visibility (use screenName — screen can be null after DPMS/output changes)

  // Allocate the lease on completion; retain its exact key until destruction.
  property string spectrumComponentId: ""
  onShouldShowChanged: updateSpectrumRegistration()

  function updateSpectrumRegistration() {
    if (!root.spectrumComponentId)
      return;
    if (root.shouldShow)
      SpectrumService.registerComponent(root.spectrumComponentId);
    else
      SpectrumService.unregisterComponent(root.spectrumComponentId);
  }

  Component.onCompleted: {
    root.spectrumComponentId = "playground-example-audio-visualizer/bar:" + String(root);
    root.updateSpectrumRegistration();
  }
  Component.onDestruction: {
    if (root.spectrumComponentId)
      SpectrumService.unregisterComponent(root.spectrumComponentId);
  }

  // Content dimensions for implicit sizing
  readonly property real contentWidth: !shouldShow ? 0 : isVerticalBar ? capsuleHeight : visualizerWidth
  readonly property real contentHeight: !shouldShow ? 0 : isVerticalBar ? visualizerWidth : capsuleHeight

  implicitWidth: contentWidth
  implicitHeight: contentHeight
  visible: shouldShow
  opacity: shouldShow ? 1.0 : 0.0

  Behavior on implicitWidth {
    NumberAnimation {
      duration: root.pluginApi.theme.animationNormal
      easing.type: Easing.InOutCubic
    }
  }
  Behavior on implicitHeight {
    NumberAnimation {
      duration: root.pluginApi.theme.animationNormal
      easing.type: Easing.InOutCubic
    }
  }

  // Store visualizer type to force re-evaluation
  readonly property string currentVisualizerType: Settings.data.audio.visualizerType

  // Visual capsule centered in parent
  Rectangle {
    id: background
    width: root.contentWidth
    height: root.contentHeight
    anchors.centerIn: parent
    radius: root.pluginApi.theme.radiusS
    color: root.pluginApi.theme.capsuleColor
    border.color: root.pluginApi.theme.capsuleBorderColor
    border.width: root.layout?.capsuleBorderWidth ?? 0

    // When visualizer type or playback changes, shouldShow updates automatically
    // The Loader dynamically loads the appropriate visualizer based on settings
    Loader {
      id: visualizerLoader
      anchors.fill: parent
      anchors.margins: root.pluginApi.theme.marginS
      active: shouldShow
      asynchronous: true

      sourceComponent: {
        switch (currentVisualizerType) {
        case "linear":
          return linearComponent;
        case "mirrored":
          return mirroredComponent;
        case "wave":
          return waveComponent;
        default:
          return null;
        }
      }
    }
  }

  function openWidgetMenu(item) {
    root.pluginApi?.showContextMenu(item, () => [
    {
      "label": I18n.tr("actions.cycle-visualizer"),
      "id": "cycle-visualizer",
      "icon": "chart-column"
    },
    ], action => {
      if (action === "cycle-visualizer") {
        const types = ["linear", "mirrored", "wave"];
        const currentIndex = types.indexOf(currentVisualizerType);
        const nextIndex = (currentIndex + 1) % types.length;
        Settings.data.audio.visualizerType = types[nextIndex];
      }
    });
  }

  // Click to cycle through visualizer types
  MouseArea {
    id: mouseArea
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    onClicked: mouse => {
      if (mouse.button === Qt.RightButton) {
        if (screen) {
          root.openWidgetMenu(root);
        }
      } else {
        const types = ["linear", "mirrored", "wave"];
        const currentIndex = types.indexOf(currentVisualizerType);
        const nextIndex = (currentIndex + 1) % types.length;
        Settings.data.audio.visualizerType = types[nextIndex];
      }
    }
  }

  Component {
    id: linearComponent
    NLinearSpectrum {
      anchors.fill: parent
      values: SpectrumService.values
      fillColor: root.fillColor
      showMinimumSignal: true
      vertical: root.isVerticalBar
      barPosition: root.barPosition
      mirrored: Settings.data.audio.spectrumMirrored
    }
  }

  Component {
    id: mirroredComponent
    NMirroredSpectrum {
      anchors.fill: parent
      values: SpectrumService.values
      fillColor: root.fillColor
      showMinimumSignal: true
      vertical: root.isVerticalBar
      mirrored: Settings.data.audio.spectrumMirrored
    }
  }

  Component {
    id: waveComponent
    NWaveSpectrum {
      anchors.fill: parent
      values: SpectrumService.values
      fillColor: root.fillColor
      showMinimumSignal: true
      vertical: root.isVerticalBar
      mirrored: Settings.data.audio.spectrumMirrored
    }
  }
}
