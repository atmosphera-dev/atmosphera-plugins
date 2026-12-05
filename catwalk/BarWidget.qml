import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Modules.Bar.Extras
import qs.Services.System
import qs.Services.UI
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  // Per-screen bar properties
  readonly property string screenName: screen?.name ?? ""
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool barIsVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)

  property url currentIconSource

  property string tooltipText: {
    if (!pluginApi)
      return "";
    return root.isRunning ? (pluginApi.tr("tooltip.running") || "Running") : (pluginApi.tr("tooltip.sleeping") || "Sleeping");
  }

  property string tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection()
  property bool allowClickWhenDisabled: false
  property bool hovering: false

  property color colorBg: root.theme.mSurfaceVariant
  property color colorFg: root.theme.mPrimary
  property color colorBgHover: root.theme.mHover
  property color colorFgHover: root.theme.mOnHover
  property color colorBorder: root.theme.mOutline
  property color colorBorderHover: root.theme.mOutline
  property real customRadius: root.theme.radiusL

  signal entered
  signal exited
  signal clicked
  signal rightClicked
  signal middleClicked
  signal wheel(int angleDelta)

  readonly property real contentWidth: barIsVertical ? capsuleHeight : Math.round(capsuleHeight + root.theme.marginXS * 2)
  readonly property real contentHeight: capsuleHeight

  implicitWidth: contentWidth
  implicitHeight: contentHeight

  // --- Catwalk Specific Logic ---
  property int frameIndex: 0
  property int idleFrameIndex: 0
  readonly property bool isRunning: root.settingsConsumer?.isRunning ?? false
  readonly property var icons: root.pluginApi?.mainInstance?.icons || []
  readonly property var idleIcons: root.pluginApi?.mainInstance?.idleIcons || []
  readonly property real cpuUsage: root.settingsConsumer?.cpuUsage ?? 0

  function openPanel() {
    if (pluginApi) {
      var result = pluginApi.openPanel(root.screen);
      Logger.i("Catwalk", "OpenPanel result:", result);
    } else {
      Logger.e("Catwalk", "PluginAPI is null");
    }
  }

  function openExternalMonitor() {
    Quickshell.execDetached(["sh", "-c", Settings.data.systemMonitor.externalMonitor]);
  }

  Timer {
    interval: Math.max(30, 200 - root.cpuUsage * 1.7)
    running: root.isRunning
    repeat: true
    onTriggered: {
      root.frameIndex = (root.frameIndex + 1) % root.icons.length;
    }
  }

  Timer {
    interval: 400
    running: !root.isRunning
    repeat: true
    onTriggered: {
      root.idleFrameIndex = (root.idleFrameIndex + 1) % root.idleIcons.length;
    }
  }

  currentIconSource: (root.icons && root.icons.length > 0 && root.idleIcons && root.idleIcons.length > 0) ? (root.isRunning ? Qt.resolvedUrl(root.icons[root.frameIndex % root.icons.length]) : Qt.resolvedUrl(root.idleIcons[root.idleFrameIndex % root.idleIcons.length])) : ""

  Rectangle {
    id: visualCapsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    opacity: root.enabled ? root.theme.opacityFull : root.theme.opacityMedium
    color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    radius: Math.min((customRadius >= 0 ? customRadius : root.theme.iRadiusL), width / 2)
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    Behavior on color {
      ColorAnimation {
        duration: root.theme.animationNormal
        easing.type: Easing.InOutQuad
      }
    }

    Image {
      id: iconImage
      source: root.currentIconSource
      x: root.theme.pixelAlignCenter(parent.width, width)
      y: root.theme.pixelAlignCenter(parent.height, height)

      width: root.theme.toOdd(visualCapsule.width - root.theme.marginXS * 2)
      height: width

      // Render SVG at exact target size for crisp output
      sourceSize: Qt.size(width, height)
      fillMode: Image.PreserveAspectFit
      smooth: true
      mipmap: false

      // This enables the "mask" behavior to recolor the icon
      layer.enabled: true
      layer.effect: MultiEffect {
        colorization: 1.0
        colorizationColor: Settings.data.colorSchemes.darkMode ? "white" : "black"
      }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    hoverEnabled: true
    onEntered: {
      root.hovering = true;
      if (root.tooltipText) {
        root.pluginApi?.showTooltip?.(root, root.tooltipText, { side: root.tooltipDirection });
      }
      root.entered();
    }
    onExited: {
      root.hovering = false;
      root.pluginApi?.hideTooltip?.(root);
      root.exited();
    }
    onClicked: function (mouse) {
      root.pluginApi?.hideTooltip?.(root);

      Logger.i("Catwalk", "Clicked! API:", !!pluginApi, "Screen:", root.screen ? root.screen.name : "null");

      if (!root.enabled && !root.allowClickWhenDisabled) {
        return;
      }
      // Open Panel on left/right click
      // Open external monitor on middle click
      if (mouse.button === Qt.LeftButton) {
        root.openPanel();
        root.clicked();
      } else if (mouse.button === Qt.RightButton) {
        root.openPanel();
        root.rightClicked();
      } else if (mouse.button === Qt.MiddleButton) {
        root.openExternalMonitor();
        root.middleClicked();
      }
    }
    onWheel: wheel => root.wheel(wheel.angleDelta.y)
  }
}
