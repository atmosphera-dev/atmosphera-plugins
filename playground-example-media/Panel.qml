// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Media
import qs.Services.UI
import qs.Widgets
import qs.Widgets.AudioSpectrum

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  required property var pluginApi
  property ShellScreen screen

  readonly property real contentPreferredWidth: Math.round((root.isSideBySide ? 480 : 360) * root.theme.uiScaleRatio)
  // Fallback only; SmartPanel uses panelContent.contentPreferredHeight when set.

  readonly property var mediaMiniSettings: pluginApi.pluginSettings ?? ({})

  readonly property string visualizerType: (mediaMiniSettings && mediaMiniSettings.visualizerType !== undefined) ? mediaMiniSettings.visualizerType : "linear"
  readonly property bool showArtistFirst: !!(mediaMiniSettings && mediaMiniSettings.showArtistFirst !== undefined ? mediaMiniSettings.showArtistFirst : true)
  readonly property bool showAlbumArt: !!(mediaMiniSettings && mediaMiniSettings.panelShowAlbumArt !== undefined ? mediaMiniSettings.panelShowAlbumArt : true)
  readonly property bool showVisualizer: !!(mediaMiniSettings && mediaMiniSettings.showVisualizer !== undefined ? mediaMiniSettings.showVisualizer : true)
  readonly property bool compactMode: !!(mediaMiniSettings && mediaMiniSettings.compactMode !== undefined ? mediaMiniSettings.compactMode : false)
  readonly property string scrollingMode: (mediaMiniSettings && mediaMiniSettings.scrollingMode !== undefined) ? mediaMiniSettings.scrollingMode : "hover"

  readonly property bool isSideBySide: root.compactMode && root.showAlbumArt

  readonly property bool needsSpectrum: root.showVisualizer && root.visualizerType !== "" && root.visualizerType !== "none"

  // Each mounted object owns one stable lease, independent of output or placement.
  property string spectrumComponentId: ""
  onNeedsSpectrumChanged: updateSpectrumRegistration()

  function updateSpectrumRegistration() {
    if (!root.spectrumComponentId)
      return;
    if (root.needsSpectrum)
      SpectrumService.registerComponent(root.spectrumComponentId);
    else
      SpectrumService.unregisterComponent(root.spectrumComponentId);
  }

  Component.onCompleted: {
    root.spectrumComponentId = "playground-example-media/panel:" + String(root);
    root.updateSpectrumRegistration();
  }
  Component.onDestruction: {
    if (root.spectrumComponentId)
      SpectrumService.unregisterComponent(root.spectrumComponentId);
  }

  readonly property real contentPreferredHeight: playerContent.contentPreferredHeight

  Item {
    id: playerContent
    anchors.fill: parent

    property real contentPreferredHeight: mainLayout.implicitHeight + root.theme.margin2L

    property Component visualizerSource: {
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

    ColumnLayout {
      id: mainLayout
      anchors.fill: parent
      anchors.margins: root.theme.marginL
      spacing: root.theme.marginM

      NBox {
        Layout.fillWidth: true
        Layout.preferredHeight: headerRow.implicitHeight + root.theme.margin2M

        RowLayout {
          id: headerRow
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM

          AtmoIcon {
            icon: Icon.music
            pointSize: root.theme.fontSizeL
            color: root.theme.mPrimary
          }

          NText {
            text: I18n.tr("common.media-player")
            font.weight: root.theme.fontWeightBold
            pointSize: root.theme.fontSizeL
            color: root.theme.mOnSurface
            Layout.fillWidth: true
          }

          Rectangle {
            radius: root.theme.radiusS
            color: playerSelectorMouse.containsMouse ? root.theme.mPrimary : "transparent"
            implicitWidth: playerRow.implicitWidth + root.theme.marginM
            implicitHeight: root.theme.baseWidgetSize * 0.8
            visible: MediaService.getAvailablePlayers().length > 1

            RowLayout {
              id: playerRow
              anchors.centerIn: parent
              spacing: root.theme.marginXS

              NText {
                text: MediaService.currentPlayer ? MediaService.currentPlayer.identity : "Select Player"
                pointSize: root.theme.fontSizeXS
                color: playerSelectorMouse.containsMouse ? root.theme.mOnPrimary : root.theme.mOnSurfaceVariant
              }
              AtmoIcon {
                icon: Icon.chevronDown
                pointSize: root.theme.fontSizeXS
                color: playerSelectorMouse.containsMouse ? root.theme.mOnPrimary : root.theme.mOnSurfaceVariant
              }
            }

            MouseArea {
              id: playerSelectorMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: playerContextMenu.open()
            }

            Popup {
              id: playerContextMenu
              x: 0
              y: parent.height
              width: 160
              padding: root.theme.marginS

              background: Rectangle {
                color: root.theme.mSurfaceVariant
                border.color: root.theme.mOutline
                border.width: root.theme.borderS
                radius: root.theme.iRadiusM
              }

              contentItem: ColumnLayout {
                spacing: 0
                Repeater {
                  model: MediaService.getAvailablePlayers()
                  delegate: Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    color: "transparent"

                    Rectangle {
                      anchors.fill: parent
                      color: itemMouse.containsMouse ? root.theme.mPrimary : "transparent"
                      radius: root.theme.iRadiusS
                    }

                    RowLayout {
                      anchors.fill: parent
                      anchors.margins: root.theme.marginS
                      spacing: root.theme.marginS

                      AtmoIcon {
                        visible: MediaService.currentPlayer && MediaService.currentPlayer.identity === modelData.identity
                        icon: Icon.check
                        color: itemMouse.containsMouse ? root.theme.mOnPrimary : root.theme.mPrimary
                        pointSize: root.theme.fontSizeS
                      }

                      NText {
                        text: modelData.identity
                        pointSize: root.theme.fontSizeS
                        color: itemMouse.containsMouse ? root.theme.mOnPrimary : root.theme.mOnSurface
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                      }
                    }

                    MouseArea {
                      id: itemMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: {
                        MediaService.currentPlayer = modelData;
                        playerContextMenu.close();
                      }
                    }
                  }
                }
              }
            }
          }

          AtmoIconButton {
            icon: Icon.close
            tooltipApi: root.pluginApi
            tooltipText: I18n.tr("common.close")
            baseSize: root.theme.baseWidgetSize * 0.8
            onClicked: root.pluginApi.closePanel(root.screen)
          }
        }
      }

      NBox {
        Layout.fillWidth: true
        Layout.preferredHeight: mediaContentGrid.implicitHeight + root.theme.margin2M

        // Visualizer background for content area
        Loader {
          anchors.fill: parent
          z: 0
          active: !!(root.needsSpectrum && !root.showAlbumArt)
          sourceComponent: visualizerSource
        }

        GridLayout {
          id: mediaContentGrid
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.leftMargin: root.compactMode ? root.theme.marginL : root.theme.marginM
          anchors.rightMargin: root.compactMode ? root.theme.marginL : root.theme.marginM
          anchors.topMargin: root.theme.marginM
          anchors.bottomMargin: root.theme.marginM
          columns: root.isSideBySide ? 2 : 1
          columnSpacing: root.theme.marginL
          rowSpacing: root.compactMode ? root.theme.marginL : root.theme.marginM

          // Album Art (Vertical in normal, Horizontal in compact)
          Item {
            id: albumArtItem
            readonly property real compactArtSize: Math.round(110 * root.theme.uiScaleRatio)
            // Aspect of the art the shared owner actually presented. Kept while
            // a resize re-requests the same art, reset when the track changes.
            property real artAspectRatio: 1
            readonly property string artUrl: MediaService.trackArtUrl
            onArtUrlChanged: artAspectRatio = 1
            // Non-compact: height from width÷aspect so grid implicit height does not depend on panel height (no layout loop).
            readonly property real artBoxW: root.compactMode ? compactArtSize : Math.max(parent.width, 1)
            readonly property real artBoxH: root.compactMode ? compactArtSize : (artBoxW / Math.max(artAspectRatio, 0.001))
            readonly property real fitArtW: artBoxW / artBoxH > artAspectRatio ? artBoxH * artAspectRatio : artBoxW
            readonly property real fitArtH: artBoxW / artBoxH > artAspectRatio ? artBoxH : artBoxW / artAspectRatio

            Layout.preferredWidth: fitArtW
            Layout.preferredHeight: fitArtH
            Layout.minimumWidth: fitArtW
            Layout.maximumWidth: fitArtW
            Layout.minimumHeight: fitArtH
            Layout.maximumHeight: fitArtH
            Layout.fillWidth: false
            Layout.fillHeight: false
            Layout.alignment: Qt.AlignHCenter
            visible: root.showAlbumArt

            NImageRounded {
              anchors.fill: parent
              onStatusChanged: {
                var result = imageResult;
                if (status === Image.Ready && result.decodedWidth > 0 && result.decodedHeight > 0)
                  albumArtItem.artAspectRatio = result.decodedWidth / result.decodedHeight;
              }
              radius: root.compactMode ? root.theme.radiusM : root.theme.radiusL
              imagePath: MediaService.trackArtUrl
              imageFillMode: Image.PreserveAspectCrop
              fallbackIcon: "disc"
              fallbackIconSize: root.compactMode ? root.theme.fontSizeXXXL * 3 : root.theme.fontSizeXXXL * 6
              borderWidth: 0
            }

            Loader {
              anchors.fill: parent
              anchors.margins: root.theme.marginS
              z: 2
              active: !!(root.needsSpectrum && root.showAlbumArt)
              sourceComponent: visualizerSource
            }
          }

          ColumnLayout {
            id: controlsLayout
            Layout.preferredWidth: root.compactMode ? -1 : albumArtItem.width
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignHCenter
            Layout.fillHeight: root.compactMode
            spacing: root.compactMode ? root.theme.marginXS : root.theme.marginS

            ColumnLayout {
              Layout.fillWidth: true
              spacing: 0

              NScrollText {
                Layout.fillWidth: true
                maxWidth: parent.width
                text: {
                  if (root.showArtistFirst) {
                    return MediaService.trackArtist || (MediaService.trackAlbum || "Unknown Artist");
                  } else {
                    return MediaService.trackTitle || "No Media";
                  }
                }

                scrollMode: {
                  if (root.scrollingMode === "always")
                    return NScrollText.ScrollMode.Always;
                  if (root.scrollingMode === "hover")
                    return NScrollText.ScrollMode.Hover;
                  return NScrollText.ScrollMode.Never;
                }
                fadeExtent: 0.01
                fadeCornerRadius: root.theme.radiusM

                delegate: NText {
                  pointSize: root.compactMode ? root.theme.fontSizeL : root.theme.fontSizeXL
                  font.weight: root.theme.fontWeightBold
                  color: root.theme.mOnSurface
                  horizontalAlignment: root.isSideBySide ? Text.AlignLeft : Text.AlignHCenter
                  elide: Text.ElideNone
                  wrapMode: Text.NoWrap
                }
              }

              NScrollText {
                Layout.fillWidth: true
                maxWidth: parent.width
                text: {
                  if (root.showArtistFirst) {
                    return MediaService.trackTitle || "No Media";
                  } else {
                    return MediaService.trackArtist || (MediaService.trackAlbum || "Unknown Artist");
                  }
                }

                scrollMode: {
                  if (root.scrollingMode === "always")
                    return NScrollText.ScrollMode.Always;
                  if (root.scrollingMode === "hover")
                    return NScrollText.ScrollMode.Hover;
                  return NScrollText.ScrollMode.Never;
                }
                fadeExtent: 0.01
                fadeCornerRadius: root.theme.radiusM

                delegate: NText {
                  pointSize: root.compactMode ? root.theme.fontSizeS : root.theme.fontSizeM
                  color: root.theme.mOnSurfaceVariant
                  horizontalAlignment: root.isSideBySide ? Text.AlignLeft : Text.AlignHCenter
                  elide: Text.ElideNone
                  wrapMode: Text.NoWrap
                }
              }
            }

            Item {
              id: progressWrapper
              visible: (MediaService.currentPlayer && MediaService.trackLength > 0)
              Layout.fillWidth: true
              Layout.preferredHeight: progressColumn.implicitHeight

              property real localSeekRatio: -1
              property real lastSentSeekRatio: -1
              property real seekEpsilon: 0.01
              property real progressRatio: {
                if (!MediaService.currentPlayer || MediaService.trackLength <= 0)
                  return 0;
                const r = MediaService.currentPosition / MediaService.trackLength;
                if (isNaN(r) || !isFinite(r))
                  return 0;
                return Math.max(0, Math.min(1, r));
              }

              Timer {
                id: seekDebounce
                interval: 75
                repeat: false
                onTriggered: {
                  if (MediaService.isSeeking && progressWrapper.localSeekRatio >= 0) {
                    const next = Math.max(0, Math.min(1, progressWrapper.localSeekRatio));
                    if (progressWrapper.lastSentSeekRatio < 0 || Math.abs(next - progressWrapper.lastSentSeekRatio) >= progressWrapper.seekEpsilon) {
                      MediaService.seekByRatio(next);
                      progressWrapper.lastSentSeekRatio = next;
                    }
                  }
                }
              }

              ColumnLayout {
                id: progressColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: 2

                Item {
                  Layout.fillWidth: true
                  Layout.preferredHeight: root.compactMode ? (root.theme.baseWidgetSize * 0.4) : (root.theme.baseWidgetSize * 0.5)

                  NSlider {
                    id: progressSlider
                    anchors.fill: parent
                    from: 0
                    to: 1
                    stepSize: 0
                    snapAlways: false
                    enabled: MediaService.trackLength > 0 && MediaService.canSeek
                    heightRatio: 0.4

                    value: (!MediaService.isSeeking) ? progressWrapper.progressRatio : (progressWrapper.localSeekRatio >= 0 ? progressWrapper.localSeekRatio : 0)

                    onMoved: {
                      progressWrapper.localSeekRatio = value;
                      seekDebounce.restart();
                    }
                    onPressedChanged: {
                      if (pressed) {
                        MediaService.isSeeking = true;
                        progressWrapper.localSeekRatio = value;
                        MediaService.seekByRatio(value);
                        progressWrapper.lastSentSeekRatio = value;
                      } else {
                        seekDebounce.stop();
                        MediaService.seekByRatio(value);
                        MediaService.isSeeking = false;
                        progressWrapper.localSeekRatio = -1;
                        progressWrapper.lastSentSeekRatio = -1;
                      }
                    }
                  }
                }

                RowLayout {
                  Layout.fillWidth: true
                  spacing: 0

                  NText {
                    text: MediaService.positionString || "0:00"
                    pointSize: root.theme.fontSizeXS
                    color: root.theme.mOnSurfaceVariant
                    visible: progressWrapper.visible
                  }

                  Item {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                  }

                  NText {
                    text: MediaService.lengthString || "0:00"
                    pointSize: root.theme.fontSizeXS
                    color: root.theme.mOnSurfaceVariant
                    horizontalAlignment: Text.AlignRight
                    visible: progressWrapper.visible
                  }
                }
              }
            }

            Item {
              Layout.preferredHeight: root.isSideBySide ? root.theme.marginM : root.theme.marginS
            }

            RowLayout {
              Layout.alignment: Qt.AlignHCenter
              spacing: root.isSideBySide ? root.theme.marginL : root.theme.marginXL

              AtmoIconButton {
                icon: Icon.mediaPrev
                baseSize: root.compactMode ? (root.theme.baseWidgetSize * 0.9) : (root.theme.baseWidgetSize * 1.2)
                onClicked: MediaService.previous()
              }

              Rectangle {
                implicitWidth: root.compactMode ? (root.theme.baseWidgetSize * 1.3) : (root.theme.baseWidgetSize * 1.8)
                implicitHeight: root.compactMode ? (root.theme.baseWidgetSize * 1.3) : (root.theme.baseWidgetSize * 1.8)
                radius: root.compactMode ? root.theme.iRadiusM : root.theme.iRadiusL
                color: root.theme.mPrimary

                AtmoIcon {
                  anchors.centerIn: parent
                  icon: MediaService.isPlaying ? "media-pause" : "media-play"
                  pointSize: root.compactMode ? root.theme.fontSizeL : root.theme.fontSizeXXL
                  color: root.theme.mOnPrimary
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  hoverEnabled: true
                  onEntered: parent.color = root.theme.mPrimary
                  onClicked: MediaService.playPause()
                }
              }

              AtmoIconButton {
                icon: Icon.mediaNext
                baseSize: root.compactMode ? (root.theme.baseWidgetSize * 0.9) : (root.theme.baseWidgetSize * 1.2)
                onClicked: MediaService.next()
              }
            }
          }
        }
      }
    }
  }

  // Visualizer Components
  Component {
    id: linearComponent
    NLinearSpectrum {
      width: parent.width - root.theme.marginS
      height: 20
      values: SpectrumService.values
      fillColor: root.theme.mPrimary
      opacity: 0.4
      barPosition: root.pluginApi.layoutFor(root)?.barPosition ?? "none"
      mirrored: Settings.data.audio.spectrumMirrored
    }
  }

  Component {
    id: mirroredComponent
    NMirroredSpectrum {
      width: parent.width - root.theme.marginS
      height: parent.height - root.theme.marginS
      values: SpectrumService.values
      fillColor: root.theme.mPrimary
      opacity: 0.4
      mirrored: Settings.data.audio.spectrumMirrored
    }
  }

  Component {
    id: waveComponent
    NWaveSpectrum {
      width: parent.width - root.theme.marginS
      height: parent.height - root.theme.marginS
      values: SpectrumService.values
      fillColor: root.theme.mPrimary
      opacity: 0.4
      mirrored: Settings.data.audio.spectrumMirrored
    }
  }
}
