// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.Commons
import qs.Services.Media
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  required property var pluginApi
  property ShellScreen screen

  readonly property real contentPreferredWidth: Math.round(440 * root.theme.uiScaleRatio)

  readonly property real contentPreferredHeight: panelContent.contentPreferredHeight

  Item {
    id: panelContent
    anchors.fill: parent

    // Volume state (lazy-loaded with panelContent)
    property real localOutputVolume: AudioService.volume || 0
    property bool localOutputVolumeChanging: false
    property int lastSinkId: -1

    property real localInputVolume: AudioService.inputVolume || 0
    property bool localInputVolumeChanging: false
    property int lastSourceId: -1

    readonly property bool outputVolumeGuard: outputVolumeSlider.sliderActive || localOutputVolumeChanging
    readonly property bool inputVolumeGuard: inputVolumeSlider.sliderActive || localInputVolumeChanging

    // UI state (lazy-loaded with panelContent)
    property int currentTabIndex: 0

    Component.onCompleted: {
      var vol = AudioService.volume;
      localOutputVolume = (vol !== undefined && !isNaN(vol)) ? vol : 0;
      var inputVol = AudioService.inputVolume;
      localInputVolume = (inputVol !== undefined && !isNaN(inputVol)) ? inputVol : 0;
      if (AudioService.sink) {
        lastSinkId = AudioService.sink.id;
      }
      if (AudioService.source) {
        lastSourceId = AudioService.source.id;
      }
    }

    // Reset local volume when device changes - use current device's volume
    Connections {
      target: AudioService
      function onSinkChanged() {
        if (AudioService.sink) {
          const newSinkId = AudioService.sink.id;
          if (newSinkId !== panelContent.lastSinkId) {
            panelContent.lastSinkId = newSinkId;
            // Immediately set local volume to current device's volume
            var vol = AudioService.volume;
            panelContent.localOutputVolume = (vol !== undefined && !isNaN(vol)) ? vol : 0;
          }
        } else {
          panelContent.lastSinkId = -1;
          panelContent.localOutputVolume = 0;
        }
      }
    }

    Connections {
      target: AudioService
      function onSourceChanged() {
        if (AudioService.source) {
          const newSourceId = AudioService.source.id;
          if (newSourceId !== panelContent.lastSourceId) {
            panelContent.lastSourceId = newSourceId;
            // Immediately set local volume to current device's volume
            var vol = AudioService.inputVolume;
            panelContent.localInputVolume = (vol !== undefined && !isNaN(vol)) ? vol : 0;
          }
        } else {
          panelContent.lastSourceId = -1;
          panelContent.localInputVolume = 0;
        }
      }
    }

    // Connections to update local volumes when AudioService changes
    Connections {
      target: AudioService
      function onVolumeChanged() {
        if (!panelContent.outputVolumeGuard && !AudioService.isSettingOutputVolume && AudioService.sink && AudioService.sink.id === panelContent.lastSinkId) {
          var vol = AudioService.volume;
          panelContent.localOutputVolume = (vol !== undefined && !isNaN(vol)) ? vol : 0;
        }
      }
    }

    Connections {
      target: AudioService
      function onInputVolumeChanged() {
        if (!panelContent.inputVolumeGuard && !AudioService.isSettingInputVolume && AudioService.source && AudioService.source.id === panelContent.lastSourceId) {
          var vol = AudioService.inputVolume;
          panelContent.localInputVolume = (vol !== undefined && !isNaN(vol)) ? vol : 0;
        }
      }
    }

    Connections {
      target: outputVolumeSlider
      function onSliderActiveChanged() {
        if (!outputVolumeSlider.sliderActive && AudioService.sink && AudioService.sink.id === panelContent.lastSinkId) {
          var vol = AudioService.volume;
          panelContent.localOutputVolume = (vol !== undefined && !isNaN(vol)) ? vol : 0;
        }
      }
    }

    Connections {
      target: inputVolumeSlider
      function onSliderActiveChanged() {
        if (!inputVolumeSlider.sliderActive && AudioService.source && AudioService.source.id === panelContent.lastSourceId) {
          var vol = AudioService.inputVolume;
          panelContent.localInputVolume = (vol !== undefined && !isNaN(vol)) ? vol : 0;
        }
      }
    }

    // Timer to debounce volume changes
    // Only sync if the device hasn't changed (check by comparing IDs)
    Timer {
      interval: 100
      running: true
      repeat: true
      onTriggered: {
        // Only sync if sink hasn't changed
        if (AudioService.sink && AudioService.sink.id === panelContent.lastSinkId) {
          if (Math.abs(panelContent.localOutputVolume - AudioService.volume) >= 0.01) {
            AudioService.setVolume(panelContent.localOutputVolume);
          }
        }
        // Only sync if source hasn't changed
        if (AudioService.source && AudioService.source.id === panelContent.lastSourceId) {
          if (Math.abs(panelContent.localInputVolume - AudioService.inputVolume) >= 0.01) {
            AudioService.setInputVolume(panelContent.localInputVolume);
          }
        }
      }
    }

    // Find application streams that are actually playing audio (connected to default sink)
    // Use linkGroups to find nodes connected to the default audio sink
    // Note: We need to use link IDs since source/target properties require binding
    readonly property var appStreams: AudioService.appStreams

    // Use implicitHeight from content + margins to avoid binding loops
    property real contentPreferredHeight: mainColumn.implicitHeight + root.theme.margin2L

    ColumnLayout {
      id: mainColumn
      anchors.fill: parent
      anchors.margins: root.theme.marginL
      spacing: root.theme.marginM

      // HEADER
      NBox {
        Layout.fillWidth: true
        implicitHeight: header.implicitHeight + root.theme.margin2M

        ColumnLayout {
          id: header
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM

          RowLayout {
            AtmoIcon {
              icon: Icon.settingsAudio
              pointSize: root.theme.fontSizeXXL
              color: root.theme.mPrimary
            }

            NText {
              text: I18n.tr("panels.audio.title")
              pointSize: root.theme.fontSizeL
              font.weight: root.theme.fontWeightBold
              color: root.theme.mOnSurface
              Layout.fillWidth: true
            }

            AtmoIconButton {
              icon: Icon.close
              tooltipApi: root.pluginApi
              tooltipText: I18n.tr("common.close")
              baseSize: root.theme.baseWidgetSize * 0.8
              onClicked: {
                root.pluginApi.closePanel(root.screen);
              }
            }
          }

          NTabBar {
            id: tabBar
            Layout.fillWidth: true
            margins: root.theme.marginS
            currentIndex: panelContent.currentTabIndex
            distributeEvenly: true
            onCurrentIndexChanged: panelContent.currentTabIndex = currentIndex

            NTabButton {
              text: I18n.tr("common.volumes")
              tabIndex: 0
              checked: tabBar.currentIndex === 0
            }

            NTabButton {
              text: I18n.tr("common.devices")
              tabIndex: 1
              checked: tabBar.currentIndex === 1
            }
          }
        }
      }

      // Content Stack
      StackLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        currentIndex: panelContent.currentTabIndex

        // Applications Tab (Volume)
        NScrollView {
          id: volumeScrollView
          horizontalPolicy: ScrollBar.AlwaysOff
          verticalPolicy: ScrollBar.AsNeeded
          contentWidth: availableWidth
          reserveScrollbarSpace: false
          gradientColor: root.theme.mSurface

          ColumnLayout {
            spacing: root.theme.marginM
            width: volumeScrollView.availableWidth

            // Output Volume
            NBox {
              Layout.fillWidth: true
              Layout.preferredHeight: outputVolumeColumn.implicitHeight + root.theme.margin2M

              ColumnLayout {
                id: outputVolumeColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: root.theme.marginM
                spacing: root.theme.marginM

                RowLayout {
                  Layout.fillWidth: true
                  spacing: root.theme.marginXS

                  NText {
                    text: I18n.tr("common.output")
                    pointSize: root.theme.fontSizeM
                    color: root.theme.mPrimary
                  }

                  NText {
                    text: AudioService.sink ? (" - " + (AudioService.sink.description || AudioService.sink.name || "")) : ""
                    pointSize: root.theme.fontSizeS
                    color: root.theme.mOnSurfaceVariant
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                  }
                }

                RowLayout {
                  Layout.fillWidth: true
                  spacing: root.theme.marginM

                  NValueSlider {
                    id: outputVolumeSlider
                    Layout.fillWidth: true
                    from: 0
                    to: Settings.data.audio.volumeOverdrive ? 1.5 : 1.0
                    value: panelContent.localOutputVolume
                    stepSize: 0.01
                    heightRatio: 0.5
                    onMoved: function (value) {
                      panelContent.localOutputVolume = value;
                    }
                    onPressedChanged: function (pressed) {
                      panelContent.localOutputVolumeChanging = pressed;
                    }
                  }

                  NText {
                    text: Math.round((panelContent.outputVolumeGuard ? panelContent.localOutputVolume : AudioService.volume) * 100) + "%"
                    pointSize: root.theme.fontSizeM
                    family: Settings.data.ui.fontFixed
                    color: root.theme.mOnSurface
                    opacity: enabled ? 1.0 : 0.6
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 45 * root.theme.uiScaleRatio
                    horizontalAlignment: Text.AlignRight
                  }

                  AtmoIconButton {
                    icon: AudioService.getOutputIcon()
                    tooltipApi: root.pluginApi
                    tooltipText: I18n.tr("tooltips.output-muted")
                    baseSize: root.theme.baseWidgetSize * 0.7
                    onClicked: {
                      AudioService.suppressOutputOSD();
                      AudioService.setOutputMuted(!AudioService.muted);
                    }
                  }
                }
              }
            }

            // Input Volume
            NBox {
              Layout.fillWidth: true
              Layout.preferredHeight: inputVolumeColumn.implicitHeight + root.theme.margin2M

              ColumnLayout {
                id: inputVolumeColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: root.theme.marginM
                spacing: root.theme.marginM

                RowLayout {
                  Layout.fillWidth: true
                  spacing: root.theme.marginXS

                  NText {
                    text: I18n.tr("common.input")
                    pointSize: root.theme.fontSizeM
                    color: root.theme.mPrimary
                  }

                  NText {
                    text: AudioService.source ? (" - " + (AudioService.source.description || AudioService.source.name || "")) : ""
                    pointSize: root.theme.fontSizeS
                    color: root.theme.mOnSurfaceVariant
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                  }
                }

                RowLayout {
                  Layout.fillWidth: true
                  spacing: root.theme.marginM

                  NValueSlider {
                    id: inputVolumeSlider
                    Layout.fillWidth: true
                    from: 0
                    to: Settings.data.audio.volumeOverdrive ? 1.5 : 1.0
                    value: panelContent.localInputVolume
                    stepSize: 0.01
                    heightRatio: 0.5
                    onMoved: function (value) {
                      panelContent.localInputVolume = value;
                    }
                    onPressedChanged: function (pressed) {
                      panelContent.localInputVolumeChanging = pressed;
                    }
                  }

                  NText {
                    text: Math.round((panelContent.inputVolumeGuard ? panelContent.localInputVolume : AudioService.inputVolume) * 100) + "%"
                    pointSize: root.theme.fontSizeM
                    family: Settings.data.ui.fontFixed
                    color: root.theme.mOnSurface
                    opacity: enabled ? 1.0 : 0.6
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 45 * root.theme.uiScaleRatio
                    horizontalAlignment: Text.AlignRight
                  }

                  AtmoIconButton {
                    icon: AudioService.getInputIcon()
                    tooltipApi: root.pluginApi
                    tooltipText: I18n.tr("tooltips.input-muted")
                    baseSize: root.theme.baseWidgetSize * 0.7
                    onClicked: {
                      AudioService.suppressInputOSD();
                      AudioService.setInputMuted(!AudioService.inputMuted);
                    }
                  }
                }
              }
            }

            Repeater {
              model: panelContent.appStreams

              NBox {
                id: appBox
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredHeight: appRow.implicitHeight + root.theme.margin2M
                visible: !isCaptureStream

                property var nodeAudio: (modelData && modelData.audio) ? modelData.audio : null
                property real appVolume: (nodeAudio && nodeAudio.volume !== undefined) ? nodeAudio.volume : 0.0
                property bool appMuted: (nodeAudio && nodeAudio.muted !== undefined) ? nodeAudio.muted : false

                // Check if this is a capture stream (after node is bound)
                readonly property bool isCaptureStream: {
                  if (!modelData || !modelData.properties)
                    return false;
                  const props = modelData.properties;
                  // Exclude capture streams - check for stream.capture.sink property
                  if (props["stream.capture.sink"] !== undefined) {
                    return true;
                  }
                  const mediaClass = props["media.class"] || "";
                  // Exclude Stream/Input (capture) but allow Stream/Output (playback)
                  if (mediaClass.includes("Capture") || mediaClass === "Stream/Input" || mediaClass === "Stream/Input/Audio") {
                    return true;
                  }
                  const mediaRole = props["media.role"] || "";
                  if (mediaRole === "Capture") {
                    return true;
                  }
                  return false;
                }

                // Helper function to validate if a fuzzy match is actually related
                function isValidMatch(searchTerm, entry) {
                  if (!entry)
                    return false;
                  var search = searchTerm.toLowerCase();
                  var id = (entry.id || "").toLowerCase();
                  var name = (entry.name || "").toLowerCase();
                  var icon = (entry.icon || "").toLowerCase();
                  // Match is valid if search term appears in entry or entry appears in search
                  return id.includes(search) || name.includes(search) || icon.includes(search) || search.includes(id.split('.').pop()) || search.includes(name.replace(/\s+/g, ''));
                }

                readonly property string appName: {
                  if (!modelData)
                    return "Unknown App";

                  var props = modelData.properties;
                  var desc = modelData.description || "";
                  var name = modelData.name || "";

                  if (!props) {
                    if (desc)
                      return desc;
                    if (name) {
                      var nameParts = name.split(/[-_]/);
                      if (nameParts.length > 0 && nameParts[0])
                        return nameParts[0].charAt(0).toUpperCase() + nameParts[0].slice(1);
                      return name;
                    }
                    return "Unknown App";
                  }

                  var binaryName = props["application.process.binary"] || "";

                  // Try binary name first (fixes Electron apps like vesktop)
                  if (binaryName) {
                    var binParts = binaryName.split("/");
                    if (binParts.length > 0) {
                      var binName = binParts[binParts.length - 1].toLowerCase();
                      var entry = ThemeIcons.findAppEntry(binName);
                      // Only use entry if it's actually related to binary name
                      if (entry && entry.name && isValidMatch(binName, entry))
                        return entry.name;
                    }
                  }

                  var computedAppName = props["application.name"] || "";
                  var mediaName = props["media.name"] || "";
                  var mediaTitle = props["media.title"] || "";
                  var appId = props["application.id"] || "";

                  if (appId) {
                    var entry = ThemeIcons.findAppEntry(appId);
                    if (entry && entry.name && isValidMatch(appId, entry))
                      return entry.name;
                    if (!computedAppName) {
                      var parts = appId.split(".");
                      if (parts.length > 0 && parts[0])
                        computedAppName = parts[0].charAt(0).toUpperCase() + parts[0].slice(1);
                    }
                  }

                  if (!computedAppName && binaryName) {
                    var binParts = binaryName.split("/");
                    if (binParts.length > 0 && binParts[binParts.length - 1])
                      computedAppName = binParts[binParts.length - 1].charAt(0).toUpperCase() + binParts[binParts.length - 1].slice(1);
                  }

                  var result = computedAppName || mediaTitle || mediaName || binaryName || desc || name;

                  if (!result || result === "" || result === "Unknown App") {
                    if (name) {
                      var nameParts = name.split(/[-_]/);
                      if (nameParts.length > 0 && nameParts[0])
                        result = nameParts[0].charAt(0).toUpperCase() + nameParts[0].slice(1);
                    }
                  }

                  return result || "Unknown App";
                }

                // Tab / page / track label (browsers: media.title/name; players: artist+title when PW exposes it).
                // Many apps (notably some Spotify builds) only set a generic media.name — then there is nothing useful to show.
                readonly property string appStreamTitle: {
                  if (!modelData) {
                    return "";
                  }
                  var props = modelData.properties;
                  var artist = "";
                  var title = "";
                  var mediaName = "";
                  if (props) {
                    artist = (props["media.artist"] || "").trim();
                    title = (props["media.title"] || "").trim();
                    mediaName = (props["media.name"] || "").trim();
                  }
                  var raw = "";
                  if (title && artist) {
                    raw = artist + " — " + title;
                  } else if (title) {
                    raw = title;
                  } else if (artist) {
                    raw = artist;
                  } else if (mediaName) {
                    raw = mediaName;
                  }
                  if (!raw) {
                    raw = (modelData.description || "").trim();
                  }
                  if (!raw) {
                    return "";
                  }
                  var norm = raw.toLowerCase();
                  var mainNorm = appName.trim().toLowerCase();
                  if (norm === mainNorm) {
                    return "";
                  }
                  return raw;
                }

                readonly property string appIconName: {
                  if (!modelData)
                    return "application-x-executable";

                  var props = modelData.properties;

                  if (!props) {
                    var name = modelData.name || "";
                    if (name) {
                      var nameParts = name.split(/[-_]/);
                      if (nameParts.length > 0) {
                        var entry = ThemeIcons.findAppEntry(nameParts[0].toLowerCase());
                        if (entry && entry.icon && isValidMatch(nameParts[0].toLowerCase(), entry))
                          return entry.icon;
                      }
                    }
                    return "application-x-executable";
                  }

                  var binaryName = props["application.process.binary"] || "";
                  if (binaryName) {
                    var binParts = binaryName.split("/");
                    if (binParts.length > 0) {
                      var binName = binParts[binParts.length - 1].toLowerCase();
                      var entry = ThemeIcons.findAppEntry(binName);
                      if (entry && entry.icon && isValidMatch(binName, entry))
                        return entry.icon;
                    }
                  }

                  var iconName = props["application.icon-name"] || "";
                  if (iconName)
                    return iconName;

                  var appId = props["application.id"] || "";
                  if (appId) {
                    var entry = ThemeIcons.findAppEntry(appId);
                    if (entry && entry.icon && isValidMatch(appId, entry))
                      return entry.icon;
                  }

                  var appName = props["application.name"] || "";
                  if (appName) {
                    var entry = ThemeIcons.findAppEntry(appName.toLowerCase());
                    if (entry && entry.icon && isValidMatch(appName.toLowerCase(), entry))
                      return entry.icon;
                  }

                  var name = modelData.name || "";
                  if (name) {
                    var nameParts = name.split(/[-_]/);
                    if (nameParts.length > 0) {
                      var entry = ThemeIcons.findAppEntry(nameParts[0].toLowerCase());
                      if (entry && entry.icon && isValidMatch(nameParts[0].toLowerCase(), entry))
                        return entry.icon;
                    }
                  }

                  return "application-x-executable";
                }

                RowLayout {
                  id: appRow
                  anchors.fill: parent
                  anchors.margins: root.theme.marginM
                  spacing: root.theme.marginM

                  // App Icon
                  AtmoAppIcon {
                    id: appIconImage
                    Layout.preferredWidth: root.theme.baseWidgetSize
                    Layout.preferredHeight: root.theme.baseWidgetSize
                    name: appBox.appIconName

                    AtmoIcon {
                      anchors.fill: parent
                      icon: Icon.apps
                      pointSize: root.theme.fontSizeXL
                      color: root.theme.mPrimary
                      visible: appIconImage.status === Image.Error || appIconImage.status === Image.Null || appBox.appIconName === ""
                    }
                  }

                  // App Name and Volume Slider
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: root.theme.marginXS

                    NText {
                      text: appBox.appName || "Unknown App"
                      pointSize: root.theme.fontSizeM
                      color: root.theme.mOnSurface
                      elide: Text.ElideRight
                      Layout.fillWidth: true
                    }

                    NText {
                      visible: appBox.appStreamTitle !== ""
                      text: appBox.appStreamTitle
                      pointSize: root.theme.fontSizeS
                      color: root.theme.mOnSurfaceVariant
                      elide: Text.ElideRight
                      wrapMode: Text.NoWrap
                      maximumLineCount: 1
                      Layout.fillWidth: true
                    }

                    RowLayout {
                      Layout.fillWidth: true
                      spacing: root.theme.marginM

                      NValueSlider {
                        Layout.fillWidth: true
                        from: 0
                        to: Settings.data.audio.volumeOverdrive ? 1.5 : 1.0
                        value: (appBox.appVolume !== undefined) ? appBox.appVolume : 0.0
                        stepSize: 0.01
                        heightRatio: 0.5
                        enabled: !!(appBox.nodeAudio && appBox.modelData && appBox.modelData.ready === true)
                        onMoved: function (value) {
                          if (appBox.nodeAudio && appBox.modelData && appBox.modelData.ready === true) {
                            appBox.nodeAudio.volume = value;
                            AudioService.setPanelAppStreamVolume(appBox.modelData, value);
                          }
                        }
                      }

                      NText {
                        text: Math.round((appBox.appVolume !== undefined ? appBox.appVolume : 0.0) * 100) + "%"
                        pointSize: root.theme.fontSizeM
                        family: Settings.data.ui.fontFixed
                        color: root.theme.mOnSurface
                        opacity: enabled ? 1.0 : 0.6
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: 45 * root.theme.uiScaleRatio
                        horizontalAlignment: Text.AlignRight
                        enabled: !!(appBox.nodeAudio && appBox.modelData && appBox.modelData.ready === true)
                      }

                      // Mute Button
                      AtmoIconButton {
                        icon: (appBox.appMuted === true) ? "volume-mute" : "volume-high"
                        tooltipApi: root.pluginApi
                        tooltipText: (appBox.appMuted === true) ? I18n.tr("tooltips.unmute") : I18n.tr("tooltips.mute")
                        baseSize: root.theme.baseWidgetSize * 0.7
                        enabled: !!(appBox.nodeAudio && appBox.modelData && appBox.modelData.ready === true)
                        onClicked: {
                          if (appBox.nodeAudio && appBox.modelData && appBox.modelData.ready === true) {
                            var newMuted = !appBox.appMuted;
                            appBox.nodeAudio.muted = newMuted;
                            AudioService.setPanelAppStreamMuted(appBox.modelData, newMuted);
                          }
                        }
                      }
                    }
                  }
                }
              }
            }

            // Empty state
            NText {
              visible: panelContent.appStreams.length === 0
              text: I18n.tr("panels.audio.panel-applications-empty")
              pointSize: root.theme.fontSizeM
              color: root.theme.mOnSurfaceVariant
              horizontalAlignment: Text.AlignHCenter
              Layout.fillWidth: true
              Layout.topMargin: root.theme.marginXL
            }
          }
        }

        // Devices Tab
        NScrollView {
          id: devicesScrollView
          horizontalPolicy: ScrollBar.AlwaysOff
          verticalPolicy: ScrollBar.AsNeeded
          contentWidth: availableWidth
          reserveScrollbarSpace: false
          gradientColor: root.theme.mSurface

          // AudioService Devices
          ColumnLayout {
            spacing: root.theme.marginM
            width: devicesScrollView.availableWidth

            // -------------------------------
            // Output Devices
            ButtonGroup {
              id: sinks
            }

            NBox {
              Layout.fillWidth: true
              Layout.preferredHeight: outputColumn.implicitHeight + root.theme.margin2M

              ColumnLayout {
                id: outputColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: root.theme.marginM
                spacing: root.theme.marginS

                NText {
                  text: I18n.tr("panels.audio.devices-output-device-label")
                  pointSize: root.theme.fontSizeL
                  color: root.theme.mPrimary
                }

                Repeater {
                  model: AudioService.sinks
                  NRadioButton {
                    ButtonGroup.group: sinks
                    required property var modelData
                    pointSize: root.theme.fontSizeS
                    text: modelData.description
                    checked: AudioService.sink?.id === modelData.id
                    onClicked: {
                      AudioService.setAudioSink(modelData);
                      panelContent.localOutputVolume = AudioService.volume;
                    }
                    Layout.fillWidth: true
                  }
                }
              }
            }

            // -------------------------------
            // Input Devices
            ButtonGroup {
              id: sources
            }

            NBox {
              Layout.fillWidth: true
              Layout.preferredHeight: inputColumn.implicitHeight + root.theme.margin2M

              ColumnLayout {
                id: inputColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: root.theme.marginM
                spacing: root.theme.marginS

                NText {
                  text: I18n.tr("panels.audio.devices-input-device-label")
                  pointSize: root.theme.fontSizeL
                  color: root.theme.mPrimary
                }

                Repeater {
                  model: AudioService.sources
                  NRadioButton {
                    ButtonGroup.group: sources
                    required property var modelData
                    pointSize: root.theme.fontSizeS
                    text: modelData.description
                    checked: AudioService.source?.id === modelData.id
                    onClicked: AudioService.setAudioSource(modelData)
                    Layout.fillWidth: true
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
