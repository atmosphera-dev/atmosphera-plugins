import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets
import "components" as Components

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
  readonly property var settingsConsumer: mainInstance?.settingsConsumerFor(pluginApi?.settingsContext) ?? null
  readonly property var bridgeState: mainInstance?.state || ({})
  readonly property var bridge: bridgeState.bridge || ({})
  readonly property var hermes: bridgeState.hermes || ({})
  readonly property var session: bridgeState.session || ({})
  readonly property var summary: bridgeState.summary || ({})
  readonly property string gatewayStatus: (summary.gateway && summary.gateway.status) || "unknown"
  readonly property var cfg: pluginApi?.pluginSettings || ({})
  readonly property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
  readonly property bool clientOnlyMode: cfg.clientOnlyMode ?? defaults.clientOnlyMode ?? false
  readonly property string hermesIconPath: pluginApi?.pluginDir ? "file://" + pluginApi.pluginDir + "/assets/hermes-icon.png" : ""

  readonly property string screenName: screen ? screen.name : ""
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool isBarVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
  readonly property real barFontSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)

  readonly property bool hideWhenIdle: settingsConsumer?.hideWhenIdle ?? false
  readonly property string bridgeStatus: bridge.status || "offline"
  readonly property string hermesStatus: hermes.status || "unknown"
  readonly property bool bridgeOnline: bridgeStatus === "online"
  // When the bridge is online but Hermes has not reported a lifecycle status yet
  // (no session run / status hook), fall back to the gateway: running gateway = idle.
  readonly property string status: !bridgeOnline ? "offline"
    : (hermesStatus !== "unknown" ? hermesStatus
       : (gatewayStatus === "running" ? "idle" : "unknown"))
  readonly property bool shouldHide: hideWhenIdle && status === "idle"

  readonly property string statusIcon: {
    switch (status) {
      case "offline": return "power";
      case "idle": return "circle-check";
      case "busy": return "loader";
      case "attention": return "bell-ringing";
      case "degraded": return "alert-circle";
      case "error": return "alert-triangle";
      default: return "sparkles";
    }
  }

  readonly property color statusColor: {
    switch (status) {
      case "offline": return root.theme.mError;
      case "idle": return root.theme.mPrimary;
      case "busy": return root.theme.mPrimary;
      case "attention": return "#f59e0b";
      case "degraded": return "#f97316";
      case "error": return root.theme.mError;
      default: return root.theme.mOnSurface;
    }
  }

  readonly property string statusText: {
    switch (status) {
      case "offline": return pluginApi?.tr("status.offline");
      case "idle": return pluginApi?.tr("status.idle");
      case "busy": return pluginApi?.tr("status.busy");
      case "attention": return pluginApi?.tr("status.attention");
      case "degraded": return pluginApi?.tr("status.degraded");
      case "error": return pluginApi?.tr("status.error");
      default: return pluginApi?.tr("status.unknown");
    }
  }

  readonly property string displayText: {
    if (isBarVertical) return "";
    if (status === "idle") return "";
    if (status === "unknown") return "";
    if (status === "attention") return "!";
    return statusText;
  }

  readonly property string tooltipText: {
    var model = hermes.model ? " · " + hermes.model : "";
    var err = bridge.error ? "\n" + bridge.error : "";
    return "Hermes: " + statusText + model + err;
  }

  function openHermesPanel() {
    if (mainInstance && typeof mainInstance.openPreferredPanel === "function") {
      mainInstance.openPreferredPanel(root.screen, root, pluginApi);
      return;
    }
    pluginApi?.openPanel(root.screen, root);
  }

  readonly property real contentWidth: {
    if (shouldHide) return 0;
    return isBarVertical ? capsuleHeight : content.implicitWidth + root.theme.marginM * 2;
  }
  readonly property real contentHeight: {
    if (shouldHide) return 0;
    return isBarVertical ? content.implicitHeight + root.theme.marginM * 2 : capsuleHeight;
  }

  implicitWidth: contentWidth
  implicitHeight: contentHeight
  visible: !shouldHide

  Rectangle {
    id: visualCapsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    radius: root.theme.radiusL
    color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    Item {
      id: content
      anchors.centerIn: parent
      implicitWidth: rowLayout.visible ? rowLayout.implicitWidth : colLayout.implicitWidth
      implicitHeight: rowLayout.visible ? rowLayout.implicitHeight : colLayout.implicitHeight

      RowLayout {
        id: rowLayout
        visible: !root.isBarVertical
        spacing: root.theme.marginS

        Item {
          Layout.preferredWidth: root.barFontSize + 6
          Layout.preferredHeight: root.barFontSize + 6
          Layout.alignment: Qt.AlignVCenter

          Components.HermesAvatar {
            theme: root.theme
            anchors.fill: parent
            iconPath: root.hermesIconPath
            fallbackIcon: root.statusIcon
            statusColor: root.statusColor
            iconSize: root.barFontSize
            dotSize: 7 * root.theme.uiScaleRatio
          }
        }

        NText {
          visible: root.displayText !== ""
          text: root.displayText
          pointSize: root.barFontSize
          applyUiScale: false
          font.weight: root.theme.fontWeightSemiBold
          color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
          Layout.alignment: Qt.AlignVCenter
        }
      }

      ColumnLayout {
        id: colLayout
        visible: root.isBarVertical
        spacing: root.theme.marginXS

        Item {
          Layout.preferredWidth: root.barFontSize + 8
          Layout.preferredHeight: root.barFontSize + 8
          Layout.alignment: Qt.AlignHCenter

          Components.HermesAvatar {
            theme: root.theme
            anchors.fill: parent
            iconPath: root.hermesIconPath
            fallbackIcon: root.statusIcon
            statusColor: root.statusColor
            iconSize: root.barFontSize
            dotSize: 7 * root.theme.uiScaleRatio
          }
        }
      }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor

    onClicked: function(mouse) {
      if (mouse.button === Qt.LeftButton) {
        summaryPopup.toggleAt(root, root.screen);
      } else if (mouse.button === Qt.RightButton) {
        summaryPopup.close();
        root.openWidgetMenu();
      }
    }

    onEntered: root.pluginApi?.showTooltip?.(root, root.tooltipText)
    onExited: root.pluginApi?.hideTooltip?.(root)
  }

  function openWidgetMenu() {
    pluginApi?.showContextMenu(root, () => {
      const items = [
        { "label": pluginApi?.tr("bar.openPanel"), "id": "open", "icon": "message-circle" },
        { "label": pluginApi?.tr("bar.newSession"), "id": "new-session", "icon": "plus" },
        { "label": pluginApi?.tr("bar.interrupt"), "id": "interrupt", "icon": "octagon" },
        { "label": pluginApi?.tr("bar.refresh"), "id": "refresh", "icon": "refresh" }
      ];
      if (!root.clientOnlyMode && (root.status === "offline" || root.status === "unknown")) {
        items.push({ "label": pluginApi?.tr("bar.startGateway"), "id": "start-gateway", "icon": "power" });
      }
      return items;
    }, action => {
      if (action === "open") {
        root.openHermesPanel();
      } else if (action === "new-session") {
        mainInstance?.createSession(pluginApi.settingsContext);
        root.openHermesPanel();
      } else if (action === "interrupt") {
        mainInstance?.interrupt(pluginApi.settingsContext);
      } else if (action === "refresh") {
        mainInstance?.refreshState(pluginApi.settingsContext);
      } else if (action === "start-gateway") {
        mainInstance?.startGateway(pluginApi.settingsContext);
      }
    });
  }

  Components.SummaryPopup {
    id: summaryPopup
    barLayout: root.layout
    pluginApi: root.pluginApi
    bridgeState: root.bridgeState
    screen: root.screen

    onOpenPanel: root.openHermesPanel()
    onNewSession: {
      mainInstance?.createSession(pluginApi.settingsContext);
      root.openHermesPanel();
    }
    onInterrupt: mainInstance?.interrupt(pluginApi.settingsContext)
    onRefresh: mainInstance?.refreshState(pluginApi.settingsContext)
    onSettings: root.pluginApi?.openSettings(root)
  }
}
