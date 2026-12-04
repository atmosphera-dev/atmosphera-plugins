import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.Commons
import qs.Services.System
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true

  readonly property int modeWork: 0
  readonly property int modeShortBreak: 1
  readonly property int modeLongBreak: 2

  readonly property var mainInstance: pluginApi?.mainInstance?.timerFor(pluginApi)

  onPluginApiChanged: {
    // Force re-evaluation of mainInstance binding when pluginApi changes
    if (pluginApi && pluginApi.mainInstance) {
      mainInstanceChanged();
    }
  }

  readonly property bool compactMode: mainInstance ? mainInstance.compactMode : false
  
  // Only provide proper dimensions when mainInstance is available to prevent blank panel glitches
  readonly property bool panelReady: pluginApi !== null && mainInstance !== null && mainInstance !== undefined
  
  property real contentPreferredWidth: panelReady ? (compactMode ? 340 : 380) * root.theme.uiScaleRatio : 0
  property real contentPreferredHeight: panelReady ? (compactMode ? 240 : 360) * root.theme.uiScaleRatio : 0

  anchors.fill: parent
  
  readonly property bool isRunning: mainInstance ? mainInstance.pomodoroRunning : false
  readonly property int currentMode: mainInstance ? mainInstance.pomodoroMode : modeWork
  readonly property int remainingSeconds: mainInstance ? mainInstance.pomodoroRemainingSeconds : 0
  readonly property int totalSeconds: mainInstance ? mainInstance.pomodoroTotalSeconds : 0
  readonly property int originalTotal: mainInstance ? mainInstance.pomodoroOriginalTotal : 0
  readonly property int completedSessions: mainInstance ? mainInstance.pomodoroCompletedSessions : 0
  readonly property bool soundPlaying: mainInstance ? mainInstance.pomodoroSoundPlaying : false
  readonly property int sessionsBeforeLongBreak: mainInstance ? mainInstance.sessionsBeforeLongBreak : 4
  
  function startTimer() { if (mainInstance) mainInstance.pomodoroStart(); }
  function pauseTimer() { if (mainInstance) mainInstance.pomodoroPause(); }
  function resetSession() { if (mainInstance) mainInstance.pomodoroResetSession(); }
  function resetAll() { if (mainInstance) mainInstance.pomodoroResetAll(); }
  function skipTimer() { if (mainInstance) mainInstance.pomodoroSkip(); }
  function stopAlarm() { if (mainInstance) mainInstance.pomodoroStopAlarm(); }

  function formatTime(seconds, totalTimeSeconds) {
    const hours = Math.floor(seconds / 3600);
    const minutes = Math.floor((seconds % 3600) / 60);
    const secs = seconds % 60;

    if (!totalTimeSeconds || totalTimeSeconds === 0) {
      if (hours > 0) {
        return `${hours.toString().padStart(2, '0')}:${minutes.toString().padStart(2, '0')}:${secs.toString().padStart(2, '0')}`;
      }
      return `${minutes.toString().padStart(2, '0')}:${secs.toString().padStart(2, '0')}`;
    }

    if (totalTimeSeconds < 3600) {
      return `${minutes.toString().padStart(2, '0')}:${secs.toString().padStart(2, '0')}`;
    }
    return `${hours.toString().padStart(2, '0')}:${minutes.toString().padStart(2, '0')}:${secs.toString().padStart(2, '0')}`;
  }
  
  function getModeIcon() {
    if (currentMode === modeWork) return "brain"
    if (currentMode === modeShortBreak) return "coffee"
    if (currentMode === modeLongBreak) return "bed"
    return "clock"
  }
  
  function getModeName() {
    if (currentMode === modeWork) return pluginApi?.tr("panel.work") || "Work"
    if (currentMode === modeShortBreak) return pluginApi?.tr("panel.short-break") || "Short Break"
    if (currentMode === modeLongBreak) return pluginApi?.tr("panel.long-break") || "Long Break"
    return "Pomodoro"
  }

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"
    visible: panelReady

    ColumnLayout {
      anchors {
        fill: parent
        margins: root.theme.marginM
      }
      spacing: root.theme.marginL

      NBox {
        Layout.fillWidth: true
        Layout.fillHeight: true

        ColumnLayout {
          id: content
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM
          clip: true

          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginS

            AtmoIcon {
              icon: getModeIcon()
              pointSize: root.theme.fontSizeL
              color: root.theme.mPrimary
            }

            NText {
              text: pluginApi?.tr("panel.title") || "Pomodoro"
              pointSize: root.theme.fontSizeL
              font.weight: root.theme.fontWeightBold
              color: root.theme.mOnSurface
              Layout.fillWidth: true
            }

            Item {
              id: alarmButtonContainer
              Layout.alignment: Qt.AlignVCenter
              Layout.preferredWidth: soundPlaying ? (bellIcon.implicitWidth + root.theme.marginS) : 0
              Layout.preferredHeight: bellIcon.implicitHeight + root.theme.marginS
              clip: true

              Behavior on Layout.preferredWidth {
                NumberAnimation { duration: 150; easing.type: Easing.InOutQuad }
              }

              AtmoIcon {
                id: bellIcon
                anchors.centerIn: parent
                icon: "bell-ringing"
                pointSize: root.theme.fontSizeXL
                color: bellMouseArea.containsMouse ? Qt.lighter(root.theme.mError, 1.2) : root.theme.mError
                opacity: soundPlaying ? 1 : 0

                Behavior on opacity {
                  NumberAnimation { duration: 150 }
                }
              }

              MouseArea {
                id: bellMouseArea
                anchors.fill: parent
                hoverEnabled: true
                enabled: soundPlaying
                cursorShape: Qt.PointingHandCursor
                onClicked: stopAlarm()
              }
            }
            
            NText {
              text: (pluginApi?.tr("panel.session") || "Session") + " " + (completedSessions + 1) + "/" + sessionsBeforeLongBreak
              pointSize: root.theme.fontSizeS
              color: root.theme.mOnSurfaceVariant
            }
          }

      Item {
        id: timerDisplayItem
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.alignment: Qt.AlignHCenter
        Layout.bottomMargin: root.theme.marginM

        Canvas {
          id: progressRing
          anchors.centerIn: parent
          width: Math.min(parent.width, parent.height) * 0.9
          height: width
          visible: originalTotal > 0 && !compactMode && (isRunning || remainingSeconds > 0)
          z: -1

          property real progressRatio: {
            if (originalTotal <= 0)
              return 0;
            const ratio = remainingSeconds / originalTotal;
            return Math.max(0, Math.min(1, ratio));
          }

          onProgressRatioChanged: requestPaint()

          onPaint: {
            var ctx = getContext("2d");
            if (width <= 0 || height <= 0) {
              return;
            }

            var centerX = width / 2;
            var centerY = height / 2;
            var radius = Math.min(width, height) / 2 - 5;

            if (radius <= 0) {
              return;
            }

            ctx.reset();

            ctx.beginPath();
            ctx.arc(centerX, centerY, radius, 0, 2 * Math.PI);
            ctx.lineWidth = 6;
            ctx.strokeStyle = Qt.alpha(root.theme.mOnSurface, 0.1);
            ctx.stroke();

            if (progressRatio > 0) {
              ctx.beginPath();
              ctx.arc(centerX, centerY, radius, -Math.PI / 2, -Math.PI / 2 + progressRatio * 2 * Math.PI);
              ctx.lineWidth = 6;
              ctx.strokeStyle = root.theme.mPrimary;
              ctx.lineCap = "round";
              ctx.stroke();
            }
          }
        }

        ColumnLayout {
          anchors.centerIn: parent
          spacing: root.theme.marginS
          
          NText {
            id: modeLabel
            Layout.alignment: Qt.AlignHCenter
            text: getModeName()
            pointSize: root.theme.fontSizeM
            color: root.theme.mPrimary
            font.weight: root.theme.fontWeightMedium
          }

          NText {
            id: timerDisplay
            Layout.alignment: Qt.AlignHCenter
            font.family: Settings.data.ui.fontFixed

            readonly property bool showingHours: totalSeconds >= 3600 || remainingSeconds >= 3600

            font.pointSize: {
              const scale = compactMode ? 0.8 : 1.0;
              return (showingHours ? root.theme.fontSizeXXL * 1.3 : (root.theme.fontSizeXXL * 1.8)) * scale;
            }

            font.weight: root.theme.fontWeightBold
            color: root.theme.mPrimary

            text: formatTime(remainingSeconds, totalSeconds)
          }
        }
      }

      GridLayout {
        id: buttonGrid
        Layout.fillWidth: true
        columns: 2
        rowSpacing: root.theme.marginS
        columnSpacing: root.theme.marginS
        uniformCellWidths: true

        NButton {
          id: startButton
          Layout.fillWidth: true
          Layout.preferredWidth: 1
          text: isRunning ? (pluginApi?.tr("panel.pause") || "Pause") : (totalSeconds > 0 ? (pluginApi?.tr("panel.resume") || "Resume") : (pluginApi?.tr("panel.start") || "Start"))
          icon: isRunning ? "player-pause" : "player-play"
          onClicked: {
            if (isRunning) {
              pauseTimer();
            } else {
              startTimer();
            }
          }
        }

        NButton {
          id: skipButton
          Layout.fillWidth: true
          Layout.preferredWidth: 1
          text: pluginApi?.tr("panel.skip") || "Skip"
          icon: "player-skip-forward"
          enabled: isRunning || remainingSeconds > 0 || totalSeconds > 0
          onClicked: {
            skipTimer();
          }
        }

        NButton {
          id: resetButton
          Layout.fillWidth: true
          Layout.preferredWidth: 1
          text: pluginApi?.tr("panel.reset") || "Reset"
          icon: "refresh"
          enabled: isRunning || remainingSeconds > 0 || soundPlaying
          onClicked: {
            resetSession();
          }
        }

        NButton {
          id: resetAllButton
          Layout.fillWidth: true
          Layout.preferredWidth: 1
          text: pluginApi?.tr("panel.reset-all") || "Reset All"
          icon: "rotate"
          enabled: isRunning || remainingSeconds > 0 || soundPlaying || completedSessions > 0
          onClicked: {
            resetAll();
          }
        }
      }
        }
      }
    }
  }
}
