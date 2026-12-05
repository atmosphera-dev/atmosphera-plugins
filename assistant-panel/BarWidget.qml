import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets
import qs.Services.System
import "Constants.js" as Constants

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)

  // Required properties for bar widgets
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  // Access main instance for state
  readonly property var mainInstance: pluginApi?.mainInstance
  readonly property bool isGenerating: mainInstance?.isGenerating || false
  readonly property int messageCount: mainInstance?.messages?.length || 0

  // Property to check if an API key is configured
  readonly property bool hasApiKey: {
    var provider = pluginApi?.pluginSettings?.ai?.provider || Constants.Providers.GOOGLE;

    // Check environment variable first (generic key check)
    var envVarName = provider === Constants.Providers.GOOGLE ? "NOCTALIA_AP_GOOGLE_API_KEY" : "NOCTALIA_AP_OPENAI_COMPATIBLE_API_KEY";

    var envKey = Quickshell.env(envVarName) || "";
    if (envKey !== "")
      return true;

    // Check specific provider setting
    var settingsKey = pluginApi?.pluginSettings?.ai?.apiKeys?.[provider] || "";

    // For OpenAI Compatible Local mode, key is not required
    if (provider === Constants.Providers.OPENAI_COMPATIBLE) {
      var isLocal = pluginApi?.pluginSettings?.ai?.openaiLocal ?? false;
      if (isLocal)
        return true;
    }

    return settingsKey.trim() !== "";
  }

  // Per-screen bar properties
  readonly property string screenName: screen ? screen.name : ""
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real barHeight: root.layout?.barHeight ?? root.theme.getBarHeightForScreen(screenName)
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
  readonly property real barFontSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)

  readonly property real contentWidth: capsuleHeight
  readonly property real contentHeight: capsuleHeight

  // Plugin UI scale (per-plugin setting)
  readonly property real uiScale: pluginApi?.pluginSettings?.scale ?? pluginApi?.manifest?.metadata?.defaultSettings?.scale ?? 1

  implicitWidth: contentWidth
  implicitHeight: contentHeight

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

    AtmoIcon {
      id: iconWidget
      anchors.centerIn: parent
      icon: root.isGenerating ? "loader-2" : "sparkles"
      color: {
        if (root.isGenerating)
          return root.theme.mPrimary;
        if (!root.hasApiKey)
          return root.theme.mOnSurfaceVariant;
        return root.theme.mOnSurface;
      }
      applyUiScale: false

      // Rotation animation when generating
      RotationAnimation on rotation {
        running: root.isGenerating
        from: 0
        to: 360
        duration: 1000
        loops: Animation.Infinite
      }

      // Reset rotation when not generating
      Binding {
        target: iconWidget
        property: "rotation"
        value: 0
        when: !root.isGenerating
      }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    onEntered: {
      root.pluginApi?.showTooltip?.(root, buildTooltip());
    }

    onExited: {
      root.pluginApi?.hideTooltip?.(root);
    }

    onClicked: function (mouse) {
      if (mouse.button === Qt.LeftButton) {
        if (pluginApi) {
          pluginApi.openPanel(root.screen, root);
        }
      } else if (mouse.button === Qt.RightButton) {
        root.openWidgetMenu();
      }
    }
  }

  function openWidgetMenu() {
    pluginApi?.showContextMenu(root, () => [
      {
        "label": pluginApi?.tr("menu.openPanel"),
        "id": "open",
        "icon": "external-link"
      },
      {
        "label": pluginApi?.tr("menu.clearHistory"),
        "id": "clear",
        "icon": "trash"
      }
    ], action => {
      if (action === "open") {
        pluginApi?.openPanel(root.screen, root);
      } else if (action === "clear") {
        if (mainInstance) {
          mainInstance.clearMessages(pluginApi?.settingsContext);
          root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("toast.historyCleared") });
        }
      }
    });
  }

  function buildTooltip() {
    var tooltip = pluginApi?.tr("widget.tooltipTitle");

    if (!hasApiKey) {
      tooltip += "\n" + (pluginApi?.tr("widget.noApiKey"));
      return tooltip;
    }

    var provider = pluginApi?.pluginSettings?.ai?.provider || Constants.Providers.GOOGLE;
    var providerName = mainInstance?.providers?.[provider]?.name || provider;

    tooltip += "\n" + (pluginApi?.tr("widget.provider")) + ": " + providerName;

    if (messageCount > 0) {
      tooltip += "\n" + (pluginApi?.tr("widget.messages")) + ": " + messageCount;
    }

    if (isGenerating) {
      tooltip += "\n...";
    }

    tooltip += "\n\n" + (pluginApi?.tr("widget.rightClickHint"));

    return tooltip;
  }

  Component.onCompleted: {
    Logger.i("AssistantPanel", "BarWidget initialized");
  }
}
