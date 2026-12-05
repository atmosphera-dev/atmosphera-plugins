import QtQuick
import Quickshell
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  tooltipApi: root.pluginApi

  // ── Injected Properties ──────────────────────────────────────────────
  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  // ── Configuration Logic (Fallback Pattern) ──────────────────────────
  property var cfg: pluginApi?.pluginSettings || ({})
  property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})

  readonly property string iconKey: cfg.icon ?? defaults.icon ?? "adjustments-horizontal"
  readonly property string iconColorKey: cfg.iconColor ?? defaults.iconColor ?? "primary"
  
  // ── Visual Configuration ─────────────────────────────────────────────────
  icon: iconKey
  
  // AtmoIconButton already manages tooltips automatically with these two properties:
  tooltipText: pluginApi?.tr("widget.tooltip")
  tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
  
  baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
  customRadius: root.theme.radiusM 

  colorBg: root.theme.capsuleColor
  
  // Color resolution with transparency protection (Alpha check)
  colorFg: {
    let resolved = root.theme.resolveColorKeyOptional(iconColorKey);
    if (root.containsMouse) return root.theme.mOnHover;
    return resolved.a > 0 ? resolved : root.theme.mOnSurface;
  }

  border.color: root.theme.capsuleBorderColor
  border.width: root.theme.borderS

  // Color transition smoothing
  Behavior on colorFg {
    ColorAnimation { 
      duration: root.theme.animationFast
      easing.type: Easing.InOutQuad 
    }
  }

  // ── Interacciones ────────────────────────────────────────────────────────
  onClicked: {
    if (pluginApi) {
      pluginApi.openPanel(root.screen, this);
    }
  }

  // Context menu (Right click)
  onRightClicked: pluginApi?.showContextMenu(root, [])
}