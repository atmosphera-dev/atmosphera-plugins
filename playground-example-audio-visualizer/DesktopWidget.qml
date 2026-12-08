// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Effects
import Quickshell
import qs.Commons
import qs.Services.Media
import qs.Services.Theming
import qs.Services.UI
import qs.Widgets
import qs.Widgets.AudioSpectrum

PluginDesktopWidget {
  id: root

  required property var pluginApi
  readonly property var theme: pluginApi.theme

  defaultY: 280

  readonly property var widgetMetadata: pluginApi.manifest.metadata.defaultSettings

  readonly property int visualizerWidth: (widgetData && widgetData.desktopWidth !== undefined) ? widgetData.desktopWidth : (widgetMetadata?.desktopWidth ?? 320)
  readonly property int visualizerHeight: (widgetData && widgetData.height !== undefined) ? widgetData.height : (widgetMetadata?.height ?? 72)
  readonly property string visualizerType: (widgetData && widgetData.visualizerType !== undefined) ? widgetData.visualizerType : (widgetMetadata?.visualizerType ?? "linear")
  readonly property bool hideWhenIdle: (widgetData && widgetData.desktopHideWhenIdle !== undefined) ? widgetData.desktopHideWhenIdle : (widgetMetadata?.desktopHideWhenIdle ?? false)
  readonly property string colorName: (widgetData && widgetData.desktopColorName !== undefined) ? widgetData.desktopColorName : (widgetMetadata?.desktopColorName ?? "primary")

  readonly property color fillColor: root.theme.resolveColorKey(colorName)

  readonly property bool shouldShow: visualizerType !== "" && visualizerType !== "none" && (!hideWhenIdle || MediaService.isPlaying)
  readonly property bool isHidden: !shouldShow
  readonly property bool shouldRegisterSpectrum: shouldShow

  // Keep widget visible in edit mode so users can move/configure it
  visible: !root.isHidden || DesktopWidgetRegistry.editMode


  // Each mounted object owns one stable lease, independent of output or placement.
  property string spectrumComponentId: ""
  onShouldRegisterSpectrumChanged: updateSpectrumRegistration()

  function updateSpectrumRegistration() {
    if (!root.spectrumComponentId)
      return;
    if (root.shouldRegisterSpectrum)
      SpectrumService.registerComponent(root.spectrumComponentId);
    else
      SpectrumService.unregisterComponent(root.spectrumComponentId);
  }

  Component.onCompleted: {
    root.spectrumComponentId = "playground-example-audio-visualizer/desktop:" + String(root);
    root.updateSpectrumRegistration();
  }
  Component.onDestruction: {
    if (root.spectrumComponentId)
      SpectrumService.unregisterComponent(root.spectrumComponentId);
  }

  implicitWidth: Math.round(visualizerWidth * widgetScale)
  implicitHeight: Math.round(visualizerHeight * widgetScale)
  width: implicitWidth
  height: implicitHeight

  Rectangle {
    id: visualizerMask
    anchors.fill: parent
    color: "transparent"
    radius: root.roundedCorners ? Math.min(Math.round(root.theme.radiusL * root.widgetScale), root.theme.radiusL, width / 2, height / 2) : 0
    clip: true

    Loader {
      id: visualizerLoader
      anchors.fill: parent
      anchors.margins: root.showBackground ? Math.round(root.theme.marginXS * root.widgetScale) : 0
      active: root.shouldShow
      asynchronous: true

      sourceComponent: {
        switch (root.visualizerType) {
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

  Component {
    id: linearComponent
    NLinearSpectrum {
      anchors.fill: parent
      values: SpectrumService.values
      fillColor: root.fillColor
      showMinimumSignal: true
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
      mirrored: Settings.data.audio.spectrumMirrored
    }
  }
}
