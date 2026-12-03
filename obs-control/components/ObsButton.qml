import QtQuick
import Quickshell
import qs.Commons
import qs.Widgets
import "../lib/Ui.js" as Ui

AtmoIconButtonHot {
  id: root
  tooltipApi: root.pluginApi

  property ShellScreen screen
  property var pluginApi

  readonly property var service: root.pluginApi?.mainInstance?.settingsConsumerFor(root.pluginApi.settingsContext)
  readonly property bool actionBusy: root.service?.actionBusy ?? false
  readonly property bool obsRunning: root.service?.obsRunning ?? false
  readonly property bool websocket: root.service?.websocket ?? false
  readonly property bool recording: root.service?.recording ?? false
  readonly property bool replayBuffer: root.service?.replayBuffer ?? false
  readonly property bool streaming: root.service?.streaming ?? false
  readonly property bool connected: root.obsRunning && root.websocket
  readonly property string primaryActionText: root.service?.primaryActionText ?? root.pluginApi?.tr("actions.primary.open_controls") ?? ""
  readonly property var outputState: ({
    recording: root.recording,
    replayBuffer: root.replayBuffer,
    streaming: root.streaming,
    recordDurationMs: 0,
    streamDurationMs: 0,
  })

  readonly property var activeOutputs: Ui.activeOutputs(root.pluginApi, root.outputState)
  readonly property bool hasActiveOutput: Ui.hasActiveOutputs(root.outputState)
  readonly property string currentIconName: Ui.primaryIcon(root.outputState)

  icon: ""
  hot: root.hasActiveOutput
  colorBgHot: Ui.accentBackgroundColor(root.outputState, AtmoColor, AtmoColor.mSecondary)
  colorFgHot: Ui.accentForegroundColor(root.outputState, AtmoColor, AtmoColor.mOnSecondary)
  tooltipText: Ui.quickActionTooltip(root.pluginApi, root.outputState, root.connected, root.obsRunning, root.primaryActionText)

  AtmoIcon {
    anchors.centerIn: parent
    visible: root.currentIconName !== ""
    icon: root.currentIconName
    pointSize: Math.max(1, Math.round(root.width * 0.48))
    color: {
      if ((root.enabled && root.hovering) || root.pressed) {
        return AtmoColor.mOnHover
      }

      return Ui.accentForegroundColor(root.outputState, AtmoColor, AtmoColor.mOnSecondary)
    }
  }

  AtmoIcon {
    anchors.centerIn: parent
    visible: root.currentIconName === ""
    icon: "camera-video"
    pointSize: Math.max(1, Math.round(root.width * 0.42))
    color: ((root.enabled && root.hovering) || root.pressed) ? AtmoColor.mOnHover : AtmoColor.mOnSurfaceVariant
  }

  onClicked: {
    if (!root.service || !root.screen || root.actionBusy) {
      return
    }

    root.service.runPrimaryAction(root.screen, root, root.pluginApi)
  }

  onRightClicked: {
    if (!root.service || root.actionBusy) {
      return
    }

    root.service.runSecondaryAction()
  }

  onMiddleClicked: {
    if (!root.service || root.actionBusy) {
      return
    }

    root.service.runMiddleAction()
  }

  Rectangle {
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: Style.marginXS
    visible: root.activeOutputs.length > 1
    width: Math.max(14, Math.round(root.width * 0.3))
    height: width
    radius: width / 2
    color: AtmoColor.mSurface
    border.color: AtmoColor.mOutline
    border.width: 1

    NText {
      anchors.centerIn: parent
      text: String(root.activeOutputs.length)
      pointSize: Math.max(1, Math.round(Style.fontSizeXS))
      font.weight: Style.fontWeightBold
      color: AtmoColor.mOnSurface
    }
  }
}
