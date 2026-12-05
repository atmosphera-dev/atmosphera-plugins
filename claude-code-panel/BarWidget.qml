import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets
import qs.Services.System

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

  readonly property var mainInstance: pluginApi?.mainInstance
  readonly property var settingsConsumer: mainInstance && pluginApi ? mainInstance.settingsConsumerFor(pluginApi.settingsContext) : null
  readonly property bool isGenerating: mainInstance?.isGenerating || false
  readonly property bool binaryAvailable: mainInstance?.binaryAvailable || false
  readonly property string permissionMode: settingsConsumer?.permissionMode || "default"
  readonly property bool dangerouslySkip: settingsConsumer?.dangerouslySkip || false
  readonly property int messageCount: mainInstance?.messages?.length || 0
  readonly property string sessionId: mainInstance?.sessionId || ""

  readonly property string screenName: screen ? screen.name : ""
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)

  readonly property real contentWidth: capsuleHeight
  readonly property real contentHeight: capsuleHeight

  implicitWidth: contentWidth
  implicitHeight: contentHeight

  function accentColor() {
    if (!binaryAvailable) { return root.theme.mOnSurfaceVariant; }
    if (dangerouslySkip || permissionMode === "bypassPermissions") { return root.theme.mError; }
    if (permissionMode === "acceptEdits") { return root.theme.mSecondary; }
    if (permissionMode === "plan") { return root.theme.mTertiary; }
    if (isGenerating) { return root.theme.mPrimary; }
    return root.theme.mOnSurface;
  }

  Rectangle {
    id: capsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    radius: root.theme.radiusL
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    AtmoIcon {
      id: icon
      anchors.centerIn: parent
      icon: isGenerating ? "loader-2" : "terminal"
      color: root.accentColor()
      applyUiScale: false

      RotationAnimation on rotation {
        running: root.isGenerating
        from: 0; to: 360; duration: 1000
        loops: Animation.Infinite
      }
      Binding {
        target: icon; property: "rotation"; value: 0; when: !root.isGenerating
      }
    }

    // Unread-ish dot for active session
    Rectangle {
      visible: root.sessionId !== ""
      width: root.theme.marginS; height: root.theme.marginS; radius: root.theme.radiusXXXS
      color: root.dangerouslySkip || root.permissionMode === "bypassPermissions"
             ? root.theme.mError : root.theme.mPrimary
      anchors.top: parent.top
      anchors.right: parent.right
      anchors.margins: root.theme.radiusXXXS
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    onEntered: root.pluginApi?.showTooltip?.(root, buildTooltip())
    onExited: root.pluginApi?.hideTooltip?.(root)

    onClicked: function (mouse) {
      if (mouse.button === Qt.LeftButton) {
        if (pluginApi) { pluginApi.openPanel(root.screen, root); }
      } else if (mouse.button === Qt.RightButton) {
        root.openWidgetMenu();
      }
    }
  }

  function openWidgetMenu() {
    pluginApi?.showContextMenu(root, () => [
      { "label": pluginApi.tr("menu.openPanel"), "id": "open", "icon": "external-link" },
      { "label": pluginApi.tr("menu.newSession"), "id": "newSession", "icon": "plus" },
      { "label": pluginApi.tr("menu.stop"), "id": "stop", "icon": "square" },
      { "label": pluginApi.tr("menu.clearHistory"), "id": "clear", "icon": "trash" }
    ], action => {
      if (action === "open") { pluginApi?.openPanel(root.screen, root); }
      else if (action === "newSession") { mainInstance?.newSession(pluginApi?.settingsContext); }
      else if (action === "stop") { mainInstance?.stopGeneration(); }
      else if (action === "clear") {
        mainInstance?.clearMessages(pluginApi?.settingsContext);
        root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("toast.historyCleared") });
      }
    });
  }

  function buildTooltip() {
    var t = pluginApi?.tr("widget.tooltipTitle");
    if (!binaryAvailable) {
      t += "\n" + (pluginApi?.tr("widget.notInstalled"));
      return t;
    }
    t += "\n" + (pluginApi?.tr("widget.mode")) + ": " +
         (dangerouslySkip ? "bypass (DANGEROUSLY_SKIP_PERMISSIONS)" : permissionMode);
    if (mainInstance?.lastModel) { t += "\n" + (pluginApi?.tr("widget.model")) + ": " + mainInstance.lastModel; }
    if (sessionId) { t += "\n" + (pluginApi?.tr("widget.session")) + ": " + sessionId.slice(0, 8); }
    if (messageCount > 0) { t += "\n" + (pluginApi?.tr("widget.messages")) + ": " + messageCount; }
    if (isGenerating) { t += "\n" + (pluginApi?.tr("widget.running")); }
    t += "\n\n" + (pluginApi?.tr("widget.rightClickHint"));
    return t;
  }

  Component.onCompleted: {
    Logger.i("ClaudeCode", "BarWidget initialized");
  }
}
