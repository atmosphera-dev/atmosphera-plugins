// BarWidget.qml - status-bar entry for niri-screensaver
//
// Click       → smart toggle: launch if stopped, stop if already running.
// Right-click → context menu: Trigger / Stop / Quit / Reload / Toggle / Settings.
//
// Renders a custom monitor-with-image SVG (assets/screensaver.svg) recolored
// at runtime via MultiEffect so it follows the active Noctalia theme. The
// widget is hand-rolled rather than reusing AtmoIconButton because that widget
// only renders Tabler font glyphs, and Tabler doesn't ship a "monitor
// displaying a picture" combination. The capsule background and border are
// driven by the same Style.* hooks Battery / Volume use, so the widget
// respects the user's bar.showCapsule and bar.showOutline preferences.
//
// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Widgets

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

  property bool hovering: false
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)

  // Reach back to Main.qml for centralized launcher/kill argv resolution
  readonly property var mainInstance: pluginApi?.mainInstance || null

  implicitWidth: capsuleHeight
  implicitHeight: capsuleHeight

  Rectangle {
    id: capsule
    anchors.fill: parent
    radius: Math.min(root.theme.radiusL, width / 2)
    color: root.hovering ? root.theme.mHover : root.theme.capsuleColor
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    Behavior on color {
      enabled: !root.theme.isTransitioning
      ColorAnimation { duration: root.theme.animationFast; easing.type: Easing.InOutQuad }
    }
  }

  Image {
    id: iconImage
    anchors.centerIn: parent
    width: Math.round(capsule.width * 0.66)
    height: width
    source: Qt.resolvedUrl("assets/screensaver.svg")
    sourceSize: Qt.size(width * 2, height * 2)
    fillMode: Image.PreserveAspectFit
    smooth: true
    layer.enabled: true
    layer.effect: MultiEffect {
      colorization: 1.0
      colorizationColor: root.hovering ? root.theme.mOnHover : root.theme.mOnSurface
    }
  }

  Process {
    id: launchProc
    onExited: function (code) {
      if (code !== 0) Logger.w("NiriScreensaver", "launch (bar) exited with code", code)
    }
  }
  Process {
    id: killProc
    onExited: function (code) {
      if (code !== 0) Logger.w("NiriScreensaver", "kill (bar) exited with code", code)
    }
  }

  function _runLaunch() {
    statusProbe.policy = null
    var argv = root.mainInstance ? root.mainInstance._launcherArgv(root.pluginApi.settingsContext) : []
    launchProc.command = argv
    launchProc.running = argv.length > 0
  }
  function _runKill() {
    statusProbe.policy = null
    var argv = root.mainInstance ? root.mainInstance._killArgv(root.pluginApi.settingsContext) : []
    killProc.command = argv
    killProc.running = argv.length > 0
  }

  // Smart left-click: probe running state, then stop if running else launch.
  // The probe (`niri-screensaver-launch is-running`) exits 0 when running, so
  // we branch in onExited. Falling back to launch on a probe error keeps the
  // click useful even if the status command is somehow unavailable.
  Process {
    id: statusProbe
    property var policy: null
    onExited: function (code) {
      const admitted = policy
      policy = null
      if (!admitted?.context?.current()) return
      if (code === 0) { killProc.command = admitted.kill; killProc.running = admitted.kill.length > 0 }
      else { launchProc.command = admitted.launch; launchProc.running = admitted.launch.length > 0 }
    }
  }
  function _smartToggle() {
    const context = root.pluginApi?.settingsContext
    if (!context?.current() || statusProbe.running || !root.mainInstance) return
    statusProbe.policy = {context: context, launch: root.mainInstance._launcherArgv(context), kill: root.mainInstance._killArgv(context)}
    var argv = root.mainInstance ? root.mainInstance._statusArgv()
                                 : ["niri-screensaver-launch", "is-running"]
    statusProbe.command = argv
    statusProbe.running = true
  }

  // Quit: stop the screensaver AND disable it, so Noctalia's idle won't
  // relaunch it until it's re-enabled (Toggle enabled, or Reload).
  function _runQuit() {
    root._runKill()
    if (root.pluginApi) {
      root.pluginApi.pluginSettings.enabled = false
      root.pluginApi.saveSettings()
      root.mainInstance?.applySettings(root.pluginApi.settingsContext)
    }
  }

  // Reload: full fresh-start. Stop the screensaver, restart the Noctalia shell
  // (so the systray reappears), and leave the screensaver enabled. The work runs
  // detached via setsid because `qs kill` tears down this widget's own host
  // process — the detached child outlives it and brings the shell back up.
  Process {
    id: reloadProc
    onExited: function (code) {
      if (code !== 0) Logger.w("NiriScreensaver", "reload (bar) exited with code", code)
    }
  }
  function _runReload() {
    statusProbe.policy = null
    if (root.pluginApi) {
      root.pluginApi.pluginSettings.enabled = true
      root.pluginApi.saveSettings()
      root.mainInstance?.applySettings(root.pluginApi.settingsContext)
    }
    reloadProc.command = ["sh", "-c",
      "setsid sh -c 'niri-screensaver-launch kill; "
      + "rm -f \"$HOME/.config/niri-screensaver/disabled\"; "
      + "sleep 0.3; qs kill; sleep 0.6; exec qs -c noctalia-shell' "
      + "</dev/null >/dev/null 2>&1 &"]
    reloadProc.running = true
  }

  function openWidgetMenu() {
    root.pluginApi?.showContextMenu(root, () => [
      { "label": pluginApi?.tr("barwidget.trigger"), "id": "trigger", "icon": "player-play" },
      { "label": pluginApi?.tr("barwidget.stop"),    "id": "stop",    "icon": "player-stop" },
      { "label": pluginApi?.tr("barwidget.quit"),    "id": "quit",    "icon": "logout" },
      { "label": pluginApi?.tr("barwidget.reload"),  "id": "reload",  "icon": "refresh" },
      { "label": pluginApi?.tr("barwidget.toggle"),  "id": "toggle",  "icon": "power" }
    ], action => {
      if (action === "trigger") {
        root._runLaunch()
      } else if (action === "stop") {
        root._runKill()
      } else if (action === "quit") {
        root._runQuit()
      } else if (action === "reload") {
        root._runReload()
      } else if (action === "toggle") {
        if (root.pluginApi) {
          var en = root.pluginApi.pluginSettings.enabled === true
          root.pluginApi.pluginSettings.enabled = !en
          root.pluginApi.saveSettings()
          root.mainInstance?.applySettings(root.pluginApi.settingsContext)
        }
      }
    })
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor

    onEntered: {
      root.hovering = true
      var tip = pluginApi?.tr("barwidget.tooltip")
      if (tip) {
        root.pluginApi?.showTooltip?.(root, tip)
      }
    }
    onExited: {
      root.hovering = false
      root.pluginApi?.hideTooltip?.(root)
    }
    onClicked: mouse => {
      root.pluginApi?.hideTooltip?.(root)
      if (mouse.button === Qt.RightButton) {
        root.openWidgetMenu()
      } else {
        root._smartToggle()
      }
    }
  }
}
