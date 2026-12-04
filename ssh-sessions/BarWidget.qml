import QtQuick
import QtQuick.Layouts
import Quickshell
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

  readonly property string screenName: screen?.name ?? ""
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool isBarVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
  readonly property real barFontSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)

  readonly property var mainInstance: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  readonly property int activeCount: mainInstance?.activeCount ?? 0

  readonly property real contentWidth: capsuleRow.implicitWidth + root.theme.marginM * 2
  readonly property real contentHeight: capsuleHeight

  implicitWidth: isBarVertical ? capsuleHeight : contentWidth
  implicitHeight: isBarVertical ? contentHeight : capsuleHeight

  function openWidgetMenu() {
    root.pluginApi?.showContextMenu(root, () => [
      { id: "refresh", label: root.pluginApi.tr("context.refresh"), icon: "refresh" }
    ], action => {
      if (action === "refresh") {
        root.mainInstance?.fullRefresh()
      }
    })
  }

  Rectangle {
    id: visualCapsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    radius: root.theme.radiusL
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    RowLayout {
      id: capsuleRow
      anchors.centerIn: parent
      spacing: root.theme.marginS

      AtmoIcon {
        icon: "terminal"
        color: mouseArea.containsMouse ? root.theme.mOnHover : (root.activeCount > 0 ? root.theme.mPrimary : root.theme.mOnSurface)
        applyUiScale: true
      }

      NText {
        visible: root.activeCount > 0
        text: root.activeCount.toString()
        color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mPrimary
        pointSize: root.barFontSize
        applyUiScale: false
        font.weight: Font.Normal
      }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    hoverEnabled: true

    onClicked: mouse => {
      if (mouse.button === Qt.LeftButton) {
        if (pluginApi) pluginApi.togglePanel(root.screen, root)
      } else if (mouse.button === Qt.RightButton) {
        root.openWidgetMenu()
      } else if (mouse.button === Qt.MiddleButton) {
        root.mainInstance?.fullRefresh()
      }
    }

    onEntered: {
      var m = root.mainInstance
      if (!m) {
        root.pluginApi?.showTooltip?.(root, pluginApi?.tr("widget.tooltip"))
        return
      }
      var tip = ""
      if (root.activeCount === 0) {
        tip = pluginApi?.tr("bar.noSessions")
      } else if (root.activeCount === 1) {
        tip = pluginApi?.tr("bar.oneSession")
      } else {
        tip = root.activeCount + " " + pluginApi?.tr("bar.multipleSessions")
      }
      if (root.activeCount > 0) {
        tip += "\n───────────────"
        for (var i = 0; i < m.activeSessions.length; i++) {
          var s = m.activeSessions[i]
          tip += "\n" + (s.matchedHost || s.target)
        }
      }
      root.pluginApi?.showTooltip?.(root, tip)
    }

    onExited: {
      root.pluginApi?.hideTooltip?.(root)
    }
  }
}
