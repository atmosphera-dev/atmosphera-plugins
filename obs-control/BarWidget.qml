import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.UI
import qs.Widgets
import "lib/Ui.js" as Ui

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

  readonly property var service: root.pluginApi?.mainInstance?.settingsConsumerFor(root.pluginApi.settingsContext)
  readonly property bool actionBusy: root.service?.actionBusy ?? false
  readonly property bool obsRunning: root.service?.obsRunning ?? false
  readonly property bool websocket: root.service?.websocket ?? false
  readonly property bool connected: root.obsRunning && root.websocket
  readonly property bool recording: root.service?.recording ?? false
  readonly property bool replayBuffer: root.service?.replayBuffer ?? false
  readonly property bool streaming: root.service?.streaming ?? false
  readonly property int recordDurationMs: root.service?.displayRecordDurationMs ?? 0
  readonly property int streamDurationMs: root.service?.displayStreamDurationMs ?? 0
  readonly property string primaryActionText: root.service?.primaryActionText ?? root.pluginApi?.tr("actions.primary.open_controls") ?? ""
  readonly property string barLabelMode: root.service?.barLabelMode ?? "short-label"
  readonly property bool showElapsedInBar: root.service?.showElapsedInBar ?? false
  readonly property var outputState: ({
    recording: root.recording,
    replayBuffer: root.replayBuffer,
    streaming: root.streaming,
    recordDurationMs: root.recordDurationMs,
    streamDurationMs: root.streamDurationMs,
  })

  readonly property string screenName: root.screen?.name ?? ""
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(root.screenName)
  readonly property bool isBarVertical: root.layout?.barIsVertical ?? (root.barPosition === "left" || root.barPosition === "right")
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(root.screenName)
  readonly property real barFontSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(root.screenName)

  readonly property var activeOutputs: Ui.activeOutputs(root.pluginApi, root.outputState)
  readonly property string statusTooltip: Ui.quickActionTooltip(root.pluginApi, root.outputState, root.connected, root.obsRunning, root.primaryActionText)
  readonly property bool showIdleIcon: root.activeOutputs.length === 0
  readonly property string displayText: Ui.barDisplayText(root.pluginApi, root.outputState, root.barLabelMode, root.showElapsedInBar)
  readonly property color accentColor: Ui.accentBackgroundColor(root.outputState, root.theme, root.theme.mOnSurface)
  readonly property color idleIconColor: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurfaceVariant
  readonly property string primaryIconName: Ui.primaryIcon(root.outputState)

  readonly property bool showInBar: root.service?.showInBar ?? false
  readonly property real contentWidth: root.showInBar
                                      ? (root.isBarVertical
                                          ? root.capsuleHeight
                                          : Math.round(content.implicitWidth + root.theme.marginM * 2))
                                      : 0
  readonly property real contentHeight: root.showInBar
                                       ? (root.isBarVertical
                                           ? Math.round(content.implicitHeight + root.theme.marginM * 2)
                                           : root.capsuleHeight)
                                       : 0

  visible: root.showInBar
  implicitWidth: root.contentWidth
  implicitHeight: root.contentHeight

  Rectangle {
    id: visualCapsule

    visible: root.showInBar
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    radius: root.theme.radiusL
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    Item {
      id: content

      anchors.verticalCenter: parent.verticalCenter
      anchors.left: root.isBarVertical || !root.pillDirection ? undefined : parent.left
      anchors.right: root.isBarVertical || root.pillDirection ? undefined : parent.right
      anchors.leftMargin: root.theme.marginM
      anchors.rightMargin: root.theme.marginM
      implicitWidth: horizontalContent.visible ? horizontalContent.implicitWidth : verticalContent.implicitWidth
      implicitHeight: horizontalContent.visible ? horizontalContent.implicitHeight : verticalContent.implicitHeight

      RowLayout {
        id: horizontalContent

        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.right: parent.right
        visible: !root.isBarVertical
        spacing: root.theme.marginS
        layoutDirection: root.pillDirection ? Qt.LeftToRight : Qt.RightToLeft

        AtmoIcon {
          visible: root.showIdleIcon
          icon: "camera-video"
          pointSize: Math.max(1, Math.round(root.barFontSize * 1.15))
          applyUiScale: false
          color: root.idleIconColor
          Layout.alignment: Qt.AlignVCenter
        }

        AtmoIcon {
          visible: !root.showIdleIcon && root.barLabelMode === "icon-only"
          icon: root.primaryIconName
          pointSize: Math.max(1, Math.round(root.barFontSize))
          applyUiScale: false
          color: root.accentColor
          Layout.alignment: Qt.AlignVCenter
        }

        NText {
          visible: root.displayText !== ""
          text: root.displayText
          pointSize: root.barFontSize
          applyUiScale: false
          font.weight: root.theme.fontWeightSemiBold
          color: root.accentColor
          Layout.alignment: Qt.AlignVCenter
        }
      }

      ColumnLayout {
        id: verticalContent

        anchors.centerIn: parent
        visible: root.isBarVertical
        spacing: root.theme.marginXS

        AtmoIcon {
          visible: root.showIdleIcon
          icon: "camera-video"
          pointSize: Math.max(1, Math.round(root.barFontSize))
          applyUiScale: false
          color: root.idleIconColor
          Layout.alignment: Qt.AlignHCenter
        }

        AtmoIcon {
          visible: !root.showIdleIcon && root.barLabelMode === "icon-only"
          icon: root.primaryIconName
          pointSize: Math.max(1, Math.round(root.barFontSize))
          applyUiScale: false
          color: root.accentColor
          Layout.alignment: Qt.AlignHCenter
        }

        NText {
          visible: root.displayText !== ""
          text: root.displayText
          pointSize: root.barFontSize * 0.88
          applyUiScale: false
          font.weight: root.theme.fontWeightSemiBold
          color: root.accentColor
          Layout.alignment: Qt.AlignHCenter
        }
      }
    }
  }

  MouseArea {
    id: mouseArea

    anchors.fill: parent
    enabled: root.showInBar
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor

    onEntered: {
      root.pluginApi?.showTooltip?.(root, root.statusTooltip, { side: "auto" })
    }

    onExited: {
      root.pluginApi?.hideTooltip?.(root)
    }

    onPressed: {
      root.pluginApi?.hideTooltip?.(root)
    }

    onClicked: function(mouse) {
      if (!root.service || root.actionBusy) {
        return
      }

      if (mouse.button === Qt.LeftButton) {
        root.service.runPrimaryAction(root.screen, root, root.pluginApi)
      } else if (mouse.button === Qt.RightButton) {
        root.service.runSecondaryAction()
      } else if (mouse.button === Qt.MiddleButton) {
        root.service.runMiddleAction()
      }
    }
  }
}
