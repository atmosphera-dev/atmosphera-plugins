import QtQuick
import Quickshell
import qs.Commons
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  // Injected properties
  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  // Bar layout
  readonly property string screenName: screen?.name ?? ""
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)

  // Settings
  readonly property var cfg: pluginApi?.pluginSettings || ({})
  readonly property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})

  // State from Main.qml
  readonly property var mainInstance: pluginApi?.mainInstance
  readonly property var controllers: mainInstance?.controllers ?? ({})
  readonly property int controllerCount: Object.keys(controllers).length
  readonly property bool isApplying: mainInstance?.isApplying ?? false

  readonly property string currentColor: cfg.color ?? defaults.color ?? "#0000ff"
  readonly property bool colorIcon: cfg.colorIcon ?? defaults.colorIcon ?? false
  readonly property bool hideOnEmpty: cfg.hideOnEmpty ?? defaults.hideOnEmpty ?? false

  // Battery from first controller
  readonly property var firstController: controllerCount > 0 ? controllers[Object.keys(controllers)[0]] : null
  readonly property int batteryLevel: firstController?.batteryLevel ?? -1

  visible: !hideOnEmpty || controllerCount > 0

  implicitWidth: isVertical ? capsuleHeight : contentWidth
  implicitHeight: isVertical ? contentHeight : capsuleHeight

  readonly property real iconSize: root.theme.toOdd(capsuleHeight * 0.55)
  readonly property real contentWidth: root.theme.marginM * 2 + (batteryLevel >= 0 ? batteryIcon.implicitWidth : iconSize)
  readonly property real contentHeight: isVertical ? capsuleHeight * 2 : capsuleHeight

  Rectangle {
    id: capsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    radius: root.theme.radiusL
    color: root.theme.capsuleColor
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    AtmoIcon {
      id: mainIcon
      visible: batteryLevel < 0
      anchors.centerIn: parent
      icon: controllerCount === 0 ? "bluetooth-off" : "device-gamepad"
      pointSize: root.iconSize
      color: controllerCount === 0 ? root.theme.mOnSurfaceVariant : (colorIcon ? Qt.color(currentColor) : root.theme.mPrimary)
    }

    NBattery {
      id: batteryIcon
      visible: batteryLevel >= 0
      anchors.centerIn: parent
      vertical: root.isVertical
      percentage: batteryLevel >= 0 ? batteryLevel : 0
      ready: true
      charging: false
      pluggedIn: false
      charged: false
      low: batteryLevel <= 20
      critical: batteryLevel <= 10
      baseSize: root.theme.fontSizeM

      baseColor: colorIcon ? Qt.color(currentColor) : root.theme.mPrimary
      chargingColor: baseColor
      lowColor: root.theme.mError
      textColor: root.theme.mSurface
    }

    NBusyIndicator {
      visible: isApplying
      running: isApplying
      anchors.centerIn: parent
      implicitWidth: root.iconSize
      implicitHeight: root.iconSize
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton

      onClicked: mouse => {
        if (mouse.button === Qt.LeftButton) {
          root.pluginApi?.openSettings(root);
        } else if (mouse.button === Qt.RightButton) {
          root.openWidgetMenu();
        }
      }

      onEntered: {
        let text = controllerCount > 0 ? pluginApi?.tr("bar.controllers.count", {
                                                         count: controllerCount
                                                       }) : pluginApi?.tr("bar.controllers.none");
        if (batteryLevel >= 0)
          text += "\n" + pluginApi?.tr("bar.battery", {
                                         level: batteryLevel
                                       });
        if (mainInstance?.lastError)
          text += "\n" + pluginApi?.tr("bar.error", {
                                         msg: mainInstance.lastError
                                       });
        root.pluginApi?.showTooltip?.(root, text);
      }
      onExited: root.pluginApi?.hideTooltip?.(root)
    }
  }

  function openWidgetMenu() {
    pluginApi?.showContextMenu(root, () => [
      {
        "label": pluginApi?.tr("menu.scan"),
        "id": "scan",
        "icon": "refresh"
      }
    ], action => {
      if (action === "scan") {
        mainInstance?.scanControllers();
      }
    });
  }
}
