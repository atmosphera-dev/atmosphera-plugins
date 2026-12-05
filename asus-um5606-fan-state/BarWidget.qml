import QtQuick
import Quickshell
import qs.Commons
import qs.Services.UI
import qs.Widgets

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

  property int fanState: -1

  icon: getIcon()
  tooltipText: getTooltipText()
  tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
  baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
  applyUiScale: false
  customRadius: root.theme.radiusL

  colorBg: root.theme.capsuleColor
  colorFg: getColor()
  colorBgHover: root.theme.mHover
  colorFgHover: root.theme.mOnHover
  colorBorder: "transparent"
  colorBorderHover: "transparent"

  border.color: root.theme.capsuleBorderColor
  border.width: root.theme.capsuleBorderWidth

  Component.onCompleted: {
    if (pluginApi?.mainInstance) {
      root.fanState = pluginApi.mainInstance.fanState;
      pluginApi.mainInstance.refreshFanState();
    }
  }

  onPluginApiChanged: {
    if (pluginApi?.mainInstance) {
      root.fanState = pluginApi.mainInstance.fanState;
    }
  }

  Connections {
    target: pluginApi?.mainInstance ?? null

    function onFanStateChanged() {
      Logger.i("ASUS Fan State", `onFanStateChanged called, target: ${target}, new fanState: ${target?.fanState}`);
      if (target) {
        root.fanState = target.fanState;
      }
    }
  }

  function setFanState(value) {
    Logger.i("ASUS Fan State", `setFanState called with value ${value}, pluginApi.mainInstance: ${pluginApi?.mainInstance}`);
    if (pluginApi?.mainInstance) {
      pluginApi.mainInstance.setFanState(value);
    }
  }

  function getTooltipText() {
    switch (fanState) {
    case 0:
      return pluginApi?.tr("tooltip.standard");
    case 1:
      return pluginApi?.tr("tooltip.quiet");
    case 2:
      return pluginApi?.tr("tooltip.high");
    case 3:
      return pluginApi?.tr("tooltip.full");
    default:
      return pluginApi?.tr("tooltip.unknown");
    }
  }

  function getIcon() {
    switch (fanState) {
    case 0:
      return "car-fan";
    case 1:
      return "car-fan-1";
    case 2:
      return "car-fan-2";
    case 3:
      return "car-fan-3";
    default:
      return "car-fan";
    }
  }

  function getColor() {
    switch (fanState) {
    case 3:
      return root.theme.mPrimary;
    case 2:
      return root.theme.mTertiary;
    case 1:
      return root.theme.mSecondary;
    case 0:
      return root.theme.mOnSurface;
    default:
      return root.theme.mOnSurface;
    }
  }

  onClicked: {
    Logger.i("ASUS Fan State Widget", `Clicked, current fanState: ${fanState}`);
    setFanState((fanState + 1) % 4);
  }
}
