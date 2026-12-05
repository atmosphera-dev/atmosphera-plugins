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
  readonly property var mainInstance: pluginApi?.mainInstance
  readonly property var settingsConsumer: mainInstance?.settingsConsumerFor(pluginApi.settingsContext)
  readonly property int runningCount: mainInstance?.runningCount ?? 0
  readonly property bool hideWhenEmpty: pluginApi?.pluginSettings?.hideWhenEmpty ?? pluginApi?.manifest?.metadata?.defaultSettings?.hideWhenEmpty ?? false

  readonly property real contentWidth: capsuleRow.implicitWidth + root.theme.marginM * 2
  readonly property real contentHeight: capsuleHeight

  implicitWidth: isBarVertical ? capsuleHeight : contentWidth
  implicitHeight: isBarVertical ? contentHeight : capsuleHeight
  visible: !(hideWhenEmpty && runningCount === 0)

  function openWidgetMenu() {
    pluginApi?.showContextMenu(root, () => [
      { "label": pluginApi.tr("menu.refresh"), "id": "refresh", "icon": "refresh" },
      { "label": pluginApi.tr("menu.restart"), "id": "restart", "icon": "reload" }
    ], action => {
      if (action === "refresh") {
        root.mainInstance?.refreshAndPrune(pluginApi.settingsContext)
      } else if (action === "restart") {
        root.mainInstance?.restartService(pluginApi.settingsContext)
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
        icon: root.runningCount > 0 ? "bot" : "bot-off"
        color: mouseArea.containsMouse ? root.theme.mOnHover : (root.runningCount > 0 ? root.theme.mPrimary : root.theme.mOnSurfaceVariant)
        applyUiScale: true
      }

      NText {
        text: root.runningCount.toString()
        color: mouseArea.containsMouse ? root.theme.mOnHover : (root.runningCount > 0 ? root.theme.mPrimary : root.theme.mOnSurfaceVariant)
        pointSize: root.barFontSize
        applyUiScale: false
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
        root.mainInstance?.refreshAndPrune(pluginApi.settingsContext)
      }
    }

    onEntered: {
      root.pluginApi?.showTooltip?.(root, pluginApi?.tr("bar.tooltip", { count: root.runningCount }))
    }

    onExited: root.pluginApi?.hideTooltip?.(root)
  }
}
