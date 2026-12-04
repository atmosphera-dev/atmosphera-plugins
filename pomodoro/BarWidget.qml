import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets
import qs.Services.UI
import qs.Services.System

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

  readonly property var mainInstance: pluginApi?.mainInstance?.timerFor(pluginApi)
  readonly property bool isActive: mainInstance && (mainInstance.pomodoroRunning || mainInstance.pomodoroRemainingSeconds > 0 || mainInstance.pomodoroTotalSeconds > 0)

  readonly property int modeWork: 0
  readonly property int modeShortBreak: 1
  readonly property int modeLongBreak: 2

  readonly property string barPosition: (root.layout?.barPosition ?? Settings.data.bar.position) || "top"
  readonly property bool barIsVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")

  readonly property real contentWidth: {
    if (barIsVertical) return (root.layout?.capsuleHeight ?? root.theme.capsuleHeight)
    if (isActive) return contentRow.implicitWidth + root.theme.marginM * 2
    return (root.layout?.capsuleHeight ?? root.theme.capsuleHeight)
  }
  readonly property real contentHeight: root.layout?.capsuleHeight ?? root.theme.capsuleHeight

  implicitWidth: contentWidth
  implicitHeight: contentHeight

  function formatTime(seconds) {
    const hours = Math.floor(seconds / 3600);
    const minutes = Math.floor((seconds % 3600) / 60);
    const secs = seconds % 60;

    if (hours > 0) {
      return `${hours.toString().padStart(2, '0')}:${minutes.toString().padStart(2, '0')}:${secs.toString().padStart(2, '0')}`;
    }
    return `${minutes.toString().padStart(2, '0')}:${secs.toString().padStart(2, '0')}`;
  }

  function getModeIcon() {
    if (!mainInstance) return "clock"
    if (mainInstance.pomodoroSoundPlaying) return "bell-ringing"
    if (mainInstance.pomodoroMode === modeWork) return "brain"
    if (mainInstance.pomodoroMode === modeShortBreak) return "coffee"
    if (mainInstance.pomodoroMode === modeLongBreak) return "bed"
    return "clock"
  }

  Rectangle {
    id: visualCapsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    color: {
      if (mouseArea.containsMouse &&
          (!mainInstance || (!mainInstance.pomodoroRunning && !mainInstance.pomodoroSoundPlaying)))
        return root.theme.mHover
      return root.theme.capsuleColor
    }
    radius: root.theme.radiusL

    RowLayout {
      id: contentRow
      anchors.centerIn: parent
      spacing: root.theme.marginS
      layoutDirection: Qt.LeftToRight

      AtmoIcon {
        icon: getModeIcon()
        applyUiScale: false
        color: {
          if (mainInstance && (mainInstance.pomodoroRunning || mainInstance.pomodoroSoundPlaying)) {
            return root.theme.mPrimary
          }
          return mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
        }
      }

      NText {
        visible: !barIsVertical && mainInstance && (mainInstance.pomodoroRunning || mainInstance.pomodoroRemainingSeconds > 0 || mainInstance.pomodoroTotalSeconds > 0)
        family: Settings.data.ui.fontFixed
        pointSize: root.layout?.barFontSize ?? root.theme.barFontSize
        text: {
          if (!mainInstance) return ""
          return formatTime(mainInstance.pomodoroRemainingSeconds)
        }
        color: {
          if (mainInstance && (mainInstance.pomodoroRunning || mainInstance.pomodoroSoundPlaying)) {
            return root.theme.mPrimary
          }
          return mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
        }
      }
    }
  }

  function openWidgetMenu() {
    root.pluginApi?.showContextMenu(root, () => {
      var items = [];

      if (mainInstance) {
        if (mainInstance.pomodoroRunning || mainInstance.pomodoroRemainingSeconds > 0 || mainInstance.pomodoroTotalSeconds > 0) {
          items.push({
            "label": mainInstance.pomodoroRunning ? pluginApi.tr("panel.pause") : pluginApi.tr("panel.resume"),
            "id": "toggle",
            "icon": mainInstance.pomodoroRunning ? "media-pause" : "media-play"
          });

          items.push({
            "label": pluginApi.tr("panel.skip"),
            "id": "skip",
            "icon": "player-skip-forward"
          });

          items.push({
            "label": pluginApi.tr("panel.reset"),
            "id": "reset",
            "icon": "refresh"
          });

          items.push({
            "label": pluginApi.tr("panel.reset-all"),
            "id": "reset-all",
            "icon": "rotate"
          });
        }
      }

      return items;
    }, action => {
      if (mainInstance) {
        if (action === "toggle") {
          if (mainInstance.pomodoroRunning) {
            mainInstance.pomodoroPause();
          } else {
            mainInstance.pomodoroStart();
          }
        } else if (action === "reset") {
          mainInstance.pomodoroResetSession();
        } else if (action === "reset-all") {
          mainInstance.pomodoroResetAll();
        } else if (action === "skip") {
          mainInstance.pomodoroSkip();
        }
      }
    });
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

    onClicked: (mouse) => {
      if (mouse.button === Qt.LeftButton) {
        if (pluginApi) {
          pluginApi.openPanel(root.screen, root)
        }
      } else if (mouse.button === Qt.RightButton) {
        root.openWidgetMenu();
      } else if (mouse.button === Qt.MiddleButton) {
        if (!mainInstance)
          return
        mainInstance.pomodoroRunning
          ? mainInstance.pomodoroPause()
          : mainInstance.pomodoroStart()
      }
    }
  }
}
