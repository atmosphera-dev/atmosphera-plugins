import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets
import qs.Services.UI

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  readonly property bool pillDirection: root.layout?.pillOppositeDirection ?? BarService.getPillDirection(root)

  readonly property var mainInstance: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  readonly property bool isActive: mainInstance && mainInstance.isPlaying
  readonly property bool hasContent: mainInstance && (mainInstance.currentLyric !== "" || mainInstance.trackTitle !== "")
  readonly property bool hideWhenInactive: pluginApi?.pluginSettings?.hideWhenInactive ??
      pluginApi?.manifest?.metadata?.defaultSettings?.hideWhenInactive ?? true
  readonly property bool isVisible: isActive || !hideWhenInactive

  readonly property int widgetWidth: pluginApi?.pluginSettings?.width ||
      pluginApi?.manifest?.metadata?.defaultSettings?.width || 300

  readonly property string barPosition: (root.layout?.barPosition ?? Settings.data.bar.position) || "top"
  readonly property bool barIsVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")

  // Calculate display text
  readonly property string displayText: {
    if (!mainInstance) return ""
    if (mainInstance.currentLyric) {
      var lyric = mainInstance.currentLyric
      if (mainInstance.currentTranslation) {
        lyric += " | " + mainInstance.currentTranslation
      }
      return lyric
    }
    // Fallback to track info if no lyrics
    if (mainInstance.trackTitle) {
      if (mainInstance.trackArtist) {
        return mainInstance.trackArtist + " - " + mainInstance.trackTitle
      }
      return mainInstance.trackTitle
    }
    return ""
  }

  readonly property real contentWidth: {
    if (barIsVertical) return (root.layout?.capsuleHeight ?? root.theme.capsuleHeight)
    if (isActive && hasContent) return widgetWidth
    return (root.layout?.capsuleHeight ?? root.theme.capsuleHeight)
  }
  readonly property real contentHeight: root.layout?.capsuleHeight ?? root.theme.capsuleHeight

  implicitWidth: contentWidth
  implicitHeight: contentHeight
  visible: isVisible

  Rectangle {
    id: visualCapsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    color: root.theme.capsuleColor
    radius: root.theme.radiusL
    clip: true

    RowLayout {
      id: contentRow
      anchors.centerIn: parent
      spacing: root.theme.marginS
      layoutDirection: pillDirection ? Qt.LeftToRight : Qt.RightToLeft

      AtmoIcon {
        id: musicIcon
        icon: isActive ? "music" : "music-off"
        applyUiScale: false
        color: isActive ? root.theme.mPrimary : root.theme.mOnSurface
      }

      // Lyric container with scroll
      Item {
        id: lyricContainer
        visible: !barIsVertical && isActive && hasContent
        Layout.preferredWidth: widgetWidth - root.theme.marginM * 2 - musicIcon.width - root.theme.marginS
        Layout.preferredHeight: lyricText.implicitHeight
        clip: true

        readonly property bool needsScroll: lyricText.implicitWidth > lyricContainer.width && lyricContainer.width > 0

        NText {
          id: lyricText
          anchors.verticalCenter: parent.verticalCenter
          family: Settings.data.ui.font || ""
          pointSize: root.layout?.barFontSize ?? root.theme.barFontSize
          text: displayText
          color: isActive ? root.theme.mPrimary : root.theme.mOnSurface

          x: 0

          SequentialAnimation {
            id: scrollAnim
            running: lyricContainer.needsScroll && isActive
            loops: Animation.Infinite

            // Wait 1 second before scrolling
            PauseAnimation { duration: 1000 }

            // Scroll to the left
            NumberAnimation {
              target: lyricText
              property: "x"
              from: 0
              to: lyricContainer.width - lyricText.implicitWidth
              duration: Math.max(2000, (lyricText.implicitWidth - lyricContainer.width) * 20)
              easing.type: Easing.Linear
            }

            // Pause at the end
            PauseAnimation { duration: 1000 }

            // Reset to start
            NumberAnimation {
              target: lyricText
              property: "x"
              to: 0
              duration: 300
              easing.type: Easing.OutQuad
            }
          }

          onTextChanged: {
            x = 0
            if (lyricContainer.needsScroll) {
              scrollAnim.restart()
            } else {
              scrollAnim.stop()
            }
          }
        }
      }
    }
  }

  // Context menu
  function openWidgetMenu() {
    pluginApi?.showContextMenu(root, () => {
      const items = [];

      if (mainInstance) {
        // Play/Pause
        if (mainInstance.canPlay || mainInstance.canPause) {
          items.push({
            "label": mainInstance.isPlaying ? pluginApi.tr("menu.pause") : pluginApi.tr("menu.play"),
            "id": "play-pause",
            "icon": mainInstance.isPlaying ? "media-pause" : "media-play"
          });
        }

        // Previous
        if (mainInstance.canGoPrevious) {
          items.push({
            "label": pluginApi.tr("menu.previous"),
            "id": "previous",
            "icon": "media-prev"
          });
        }

        // Next
        if (mainInstance.canGoNext) {
          items.push({
            "label": pluginApi.tr("menu.next"),
            "id": "next",
            "icon": "media-next"
          });
        }
      }

      return items;
    }, action => {
      if (mainInstance) {
        if (action === "play-pause") {
          mainInstance.playPause();
        } else if (action === "previous") {
          mainInstance.previous();
        } else if (action === "next") {
          mainInstance.next();
        }
      }
    }, { kind: "content" });
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    acceptedButtons: Qt.RightButton

    onClicked: (mouse) => {
      if (mouse.button === Qt.RightButton) {
        root.openWidgetMenu();
      }
    }
  }
}
