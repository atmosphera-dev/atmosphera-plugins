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

  readonly property var mainInstance: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext)
  readonly property int portCount: mainInstance?.portCount ?? 0
  readonly property bool hideWhenEmpty: pluginApi?.pluginSettings?.hideWhenEmpty ?? pluginApi?.manifest?.metadata?.defaultSettings?.hideWhenEmpty ?? false

  readonly property real contentWidth: capsuleRow.implicitWidth + root.theme.marginM * 2
  readonly property real contentHeight: capsuleHeight

  implicitWidth: isBarVertical ? capsuleHeight : contentWidth
  implicitHeight: isBarVertical ? contentHeight : capsuleHeight

  visible: !(root.hideWhenEmpty && root.portCount === 0)

  function openWidgetMenu() {
    root.pluginApi?.showContextMenu(root, () => [
      { "label": pluginApi?.tr("context.refresh"), "id": "refresh", "icon": "refresh" }
    ], action => {
      if (action === "refresh") {
        root.mainInstance?.refresh()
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
        icon: "network"
        color: mouseArea.containsMouse ? root.theme.mOnHover : (root.portCount > 0 ? root.theme.mPrimary : root.theme.mOnSurface)
        applyUiScale: true
      }

      NText {
        visible: root.portCount > 0
        text: root.portCount.toString()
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
        root.mainInstance?.refresh()
      }
    }

    onEntered: {
      var m = root.mainInstance
      if (!m) {
        root.pluginApi?.showTooltip?.(root, pluginApi?.tr("widget.tooltip"))
        return
      }
      var tip = ""
      if (root.portCount === 0) {
        tip = pluginApi?.tr("bar.noPorts")
      } else {
        tip = pluginApi?.trp("bar.ports", root.portCount)
      }
      if (root.portCount > 0) {
        tip += "\n───────────────"
        var ports = m.portList
        var max = Math.min(ports.length, 10)
        for (var i = 0; i < max; i++) {
          tip += "\n:" + ports[i].port + " " + ports[i].proto
          if (ports[i].processName) tip += " " + ports[i].processName
        }
        if (ports.length > 10) tip += "\n..."
      }
      root.pluginApi?.showTooltip?.(root, tip)
    }

    onExited: {
      root.pluginApi?.hideTooltip?.(root)
    }
  }
}
