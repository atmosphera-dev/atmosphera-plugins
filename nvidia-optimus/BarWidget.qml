import QtQuick
import QtQuick.Effects
import Quickshell
import qs.Services.UI
import qs.Widgets

// Bar button: the NVIDIA "eye" mark, tinted to the active Noctalia theme — the accent
// colour (Color.mPrimary) when the dGPU is awake / driving a display, and a neutral
// colour (Color.mOnSurface) when it is asleep. Hidden when no NVIDIA dGPU is present.
AtmoIconButton {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  tooltipApi: root.pluginApi

  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)

  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  readonly property var main: pluginApi?.mainInstance
  readonly property string rt: main ? main.runtime : "unknown"
  readonly property bool ext: main ? main.external : false
  readonly property string md: main ? main.mode : "battery"
  readonly property bool present: main ? main.present : true
  readonly property bool lit: root.ext || root.rt === "active"

  visible: root.present
  icon: "" // hidden: we draw the tinted NVIDIA mark below

  tooltipText: {
    var api = root.pluginApi;
    if (root.ext)
      return api?.tr("bar.tooltip-external");
    var state = (root.rt === "active") ? api?.tr("common.state-active") : api?.tr("common.state-asleep");
    var mode = (root.md === "hdmi") ? api?.tr("common.mode-hdmi") : api?.tr("common.mode-battery");
    return api?.tr("bar.tooltip", {
      "state": state,
      "mode": mode
    });
  }
  tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
  baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
  applyUiScale: false
  customRadius: root.theme.radiusL
  colorBg: root.theme.capsuleColor
  border.color: root.theme.capsuleBorderColor
  border.width: root.theme.capsuleBorderWidth

  Item {
    id: mark
    anchors.centerIn: parent
    width: Math.round(root.buttonSize * 0.9)
    height: width

    Image {
      id: eyeImg
      anchors.fill: parent
      source: Qt.resolvedUrl("Assets/nvidia-eye.svg")
      fillMode: Image.PreserveAspectFit
      sourceSize.width: mark.width
      sourceSize.height: mark.height
      smooth: true
      mipmap: true
      visible: false // shown via the tinting effect below
    }

    MultiEffect {
      anchors.fill: eyeImg
      source: eyeImg
      colorization: 1.0
      colorizationColor: root.lit ? root.theme.mPrimary : root.theme.mOnSurface
      Behavior on colorizationColor {
        ColorAnimation {
          duration: root.theme.animationFast
        }
      }
    }
  }

  onClicked: {
    if (pluginApi)
      pluginApi.openPanel(root.screen, this);
  }
}
