import QtQuick
import QtQuick.Layouts
import Quickshell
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

  readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  readonly property var main: settingsConsumer
  readonly property bool configured: main?.isConfigured ?? false
  readonly property bool hasError: main?.hasError ?? false
  readonly property bool showNotificationBadge: pluginApi?.pluginSettings?.showNotificationBadge ?? true
  readonly property bool colorizationEnabled: pluginApi?.pluginSettings?.colorizationEnabled ?? false
  readonly property string colorizationIcon: pluginApi?.pluginSettings?.colorizationIcon ?? "Primary"
  readonly property string colorizationBadge: pluginApi?.pluginSettings?.colorizationBadge ?? "Error"
  readonly property string colorizationBadgeText: pluginApi?.pluginSettings?.colorizationBadgeText ?? "Primary"

  function getThemeColor(key) {
    switch (key) {
      case "Primary": return root.theme.mPrimary
      case "Secondary": return root.theme.mSecondary
      case "Tertiary": return root.theme.mTertiary
      case "Error": return root.theme.mError
      default: return root.theme.mOnSurface
    }
  }

  icon: "sword"
  tooltipText: buildTooltip()
  tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
  baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
  applyUiScale: false
  customRadius: root.theme.radiusL
  colorBg: root.theme.capsuleColor
  colorFg: {
    if (hasError) return root.theme.mError
    if (!configured) return root.theme.mOnSurfaceVariant
    if (colorizationEnabled && colorizationIcon !== "None") return getThemeColor(colorizationIcon)
    return root.theme.mOnSurface
  }
  colorBgHover: root.theme.mHover
  colorFgHover: root.theme.mOnHover
  colorBorder: "transparent"
  colorBorderHover: "transparent"

  border.color: root.theme.capsuleBorderColor
  border.width: root.theme.capsuleBorderWidth

  function openWidgetMenu() {
    pluginApi?.showContextMenu(root, () => [
      {
        "label": pluginApi?.tr("menu.openPanel"),
        "id": "open-panel",
        "icon": "sword",
        "enabled": root.configured
      },
      {
        "label": pluginApi?.tr("menu.refresh"),
        "id": "refresh",
        "icon": "refresh",
        "enabled": root.configured && !(root.main?.isLoading ?? false)
      },
      {
        "label": pluginApi?.tr("menu.openHabitica"),
        "id": "open-habitica",
        "icon": "external-link"
      }
    ], action => {
      if (action === "open-panel") {
        pluginApi.openPanel(root.screen, root)
      } else if (action === "refresh") {
        if (root.main && root.configured) {
          root.main.refresh()
          root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("toast.refreshing") })
        }
      } else if (action === "open-habitica") {
        Qt.openUrlExternally("https://habitica.com")
      }
    })
  }

  Rectangle {
    id: badge
    visible: root.showNotificationBadge && root.configured && (root.main?.pendingCount || 0) > 0
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.rightMargin: 2 * root.theme.uiScaleRatio
    anchors.topMargin: 2 * root.theme.uiScaleRatio
    z: 2
    height: 14 * root.theme.uiScaleRatio
    width: Math.max(height, badgeText.implicitWidth + 6 * root.theme.uiScaleRatio)
    radius: height / 2
    color: root.colorizationEnabled && root.colorizationBadge !== "None" ? root.getThemeColor(root.colorizationBadge) : root.theme.mError
    border.color: root.theme.mSurface
    border.width: root.theme.uiScaleRatio

    NText {
      id: badgeText
      anchors.centerIn: parent
      text: {
        var count = root.main?.pendingCount || 0
        return count > 99 ? "99+" : count.toString()
      }
      pointSize: root.theme.fontSizeXS * 0.8
      font.weight: Font.Bold
      color: root.colorizationEnabled && root.colorizationBadgeText !== "None" ? root.getThemeColor(root.colorizationBadgeText) : root.theme.mOnError
    }
  }

  onClicked: {
    if (!root.configured) {
      root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("toast.configure") })
      return
    }
    pluginApi.openPanel(root.screen, this)
  }

  onRightClicked: {
    root.openWidgetMenu()
  }

  function buildTooltip() {
    if (!configured) return pluginApi?.tr("tooltip.configure")
    if (hasError) return pluginApi?.tr("tooltip.error") + (main?.errorMessage || pluginApi?.tr("tooltip.unknownError"))
    if (main?.isLoading) return pluginApi?.tr("tooltip.loading")

    var tooltip = "Habitica - " + (main?.displayName() || pluginApi?.tr("tooltip.player"))
    tooltip += "\n" + (main?.levelText() || pluginApi?.tr("tooltip.levelFallback"))
    var hpFallback = pluginApi?.tr("tooltip.hpFallback")
    var xpFallback = pluginApi?.tr("tooltip.xpFallback")
    var goldFallback = pluginApi?.tr("tooltip.goldFallback")
    tooltip += "\n" + (main?.hpText() || hpFallback) + " - " + (main?.xpText() || xpFallback) + " - " + (main?.goldText() || goldFallback)
    tooltip += "\n" + (main?.dueDailiesCount || 0) + pluginApi?.tr("tooltip.dailies") + (main?.dueTodosCount || 0) + pluginApi?.tr("tooltip.todos")

    if (main?.lastFetchTimestamp) {
      var age = Math.floor(Date.now() / 1000) - main.lastFetchTimestamp
      var minutes = Math.floor(age / 60)
      if (minutes < 1) tooltip += "\n" + pluginApi?.tr("tooltip.updatedNow")
      else if (minutes < 60) tooltip += "\n" + pluginApi?.tr("tooltip.updatedMinutesPrefix") + minutes + pluginApi?.tr("tooltip.updatedMinutesSuffix")
      else tooltip += "\n" + pluginApi?.tr("tooltip.updatedMinutesPrefix") + Math.floor(minutes / 60) + pluginApi?.tr("tooltip.updatedHoursSuffix")
    }

    tooltip += "\n\n" + pluginApi?.tr("tooltip.actionsHint")
    return tooltip
  }
}
