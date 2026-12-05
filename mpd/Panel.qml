import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.Widgets
import "state.js" as State

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  // Plugin API (injected by PluginPanelSlot)
  property var pluginApi: null

  // SmartPanel required properties
  readonly property var geometryPlaceholder: panelContainer
  property real contentPreferredWidth: 340 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 130 * root.theme.uiScaleRatio
  readonly property bool allowAttach: true

  anchors.fill: parent

  // Song detail state
  property string songArtist: ""
  property string songTitle: ""
  property string songAlbum: ""
  property string songFile: ""
  property string coverArtPath: ""
  // Each song's art is written to the same file: the revision tells the
  // shared image owner that the bytes changed.
  property int coverRevision: 0

  Component.onCompleted: detailProc.running = true

  // Track whether cursor is on this panel via the shared state.js singleton so that
  // MPD.qml's widgetExitTimer knows not to close the panel when cursor moves here.
  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.NoButton
    property bool wasEntered: false

    onEntered: {
      wasEntered = true
      State.cursorOnPanel = true
      panelCloseTimer.stop()
    }

    onExited: {
      if (!wasEntered) return
      State.cursorOnPanel = false
      panelCloseTimer.start()
    }
  }

  // Close panel after cursor leaves the panel, but only if it didn't move back onto the widget.
  // State.cursorOnWidget is set by MPD.qml via the shared state.js singleton.
  Timer {
    id: panelCloseTimer
    interval: 500
    repeat: false
    onTriggered: {
      if (pluginApi && !State.cursorOnWidget)
        pluginApi.closePanel(pluginApi.panelOpenScreen)
    }
  }

  // Fetch artist / title / album / file path
  Process {
    id: detailProc
    command: ["mpc", "-f", "%artist%\t%title%\t%album%\t%file%", "current"]

    stdout: StdioCollector {
      onStreamFinished: {
        const output = this.text.trim()
        if (!output) return
        const parts = output.split("\t")
        root.songArtist = parts[0] || ""
        root.songTitle  = parts[1] || ""
        root.songAlbum  = parts[2] || ""
        root.songFile   = parts[3] || ""
        if (root.songFile) coverProc.running = true
        if (root.songFile) coverArt.running = true
      }
    }
  }

  // Fetch embedded cover art via mpc readpicture, writing binary to a temp file.
  // $1 is the song URI (relative to MPD music_directory), passed as a safe shell argument.
  Process {
    id: coverProc
    command: ["sh", "-c", 'mpc readpicture "$1" > /tmp/noctalia-mpd-cover', "sh", root.songFile]

    stdout: StdioCollector {
      onStreamFinished: {
        // stdout is empty (binary was redirected to file); this fires when done.
        // Image.cache is false, so a source change always reloads from disk.
        root.coverArtPath = "file:///tmp/noctalia-mpd-cover"
        root.coverRevision++
      }
    }
  }

  // Fetch cover art via mpc albumart, writing binary to a temp file.
  Process {
    id: coverArt
    command: ["sh", "-c", 'mpc albumart "$1" > /tmp/noctalia-mpd-coverart', "sh", root.songFile]

    stdout: StdioCollector {
      onStreamFinished: {
        // stdout is empty (binary was redirected to file); this fires when done.
        // Image.cache is false, so a source change always reloads from disk.
        root.coverArtPath = "file:///tmp/noctalia-mpd-coverart"
        root.coverRevision++
      }
    }
  }

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    Rectangle {
      anchors {
        fill: parent
        margins: root.theme.marginS
      }
      color: root.theme.capsuleColor
      radius: root.theme.radiusL
      border.color: root.theme.capsuleBorderColor
      border.width: root.theme.capsuleBorderWidth

      RowLayout {
        anchors {
          fill: parent
          margins: root.theme.marginM
        }
        spacing: root.theme.marginM

        // Cover art box — always present; AtmoIcon is fallback when no embedded art
        Rectangle {
          width: 80 * root.theme.uiScaleRatio
          height: 80 * root.theme.uiScaleRatio
          Layout.alignment: Qt.AlignVCenter
          radius: root.theme.radiusL
          color: root.theme.mSurfaceVariant
          clip: true

          // Through the shared image owner; a failure is labelled.
          NImageIcon {
            id: coverImage
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            sourceRevision: String(root.coverRevision)
            source: root.coverArtPath
          }

          AtmoIcon {
            anchors.centerIn: parent
            visible: coverImage.status !== Image.Ready
            icon: "music-note"
            color: root.theme.mOnSurface
            applyUiScale: true
          }
        }

        // Song details
        ColumnLayout {
          Layout.fillWidth: true
          Layout.fillHeight: true
          spacing: 2

          NText {
            visible: root.songArtist !== ""
            text: root.songArtist
            color: root.theme.mOnSurface
            pointSize: root.theme.fontSizeS
            font.weight: Font.Medium
            elide: Text.ElideRight
            Layout.fillWidth: true
          }

          NText {
            text: root.songTitle
            color: root.theme.mOnSurface
            pointSize: root.theme.fontSizeM
            font.weight: Font.Bold
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
          }

          NText {
            visible: root.songAlbum !== ""
            text: root.songAlbum
            color: root.theme.mOnSurface
            pointSize: root.theme.fontSizeS
            opacity: 0.7
            elide: Text.ElideRight
            Layout.fillWidth: true
          }
        }
      }
    }
  }
}
