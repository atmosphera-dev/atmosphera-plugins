import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets
import "components" as Components

Item {
  id: root

  property var pluginApi: null

  readonly property var mainInstance: pluginApi?.mainInstance
  readonly property var settingsConsumer: mainInstance?.settingsConsumerFor(pluginApi?.settingsContext) ?? null
  property var _lifetime: ({alive:true})
  Component.onDestruction: _lifetime.alive = false
  readonly property var cfg: pluginApi?.pluginSettings || ({})
  readonly property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
  readonly property var bridgeState: mainInstance?.state || ({})
  readonly property var bridge: bridgeState.bridge || ({})
  readonly property var hermes: bridgeState.hermes || ({})
  readonly property var session: bridgeState.session || ({})
  readonly property var approval: bridgeState.approval || ({})
  readonly property var messages: bridgeState.messages || []
  readonly property var summary: bridgeState.summary || ({})
  readonly property var activity: summary.activity || ({})
  readonly property var modelSummary: summary.model || ({})
  readonly property bool hasSession: (session.id || session.stored_id || "") !== ""
  readonly property bool bridgeOnline: (bridge.status || "offline") === "online"
  readonly property bool isBusy: session.running || (hermes.status || "") === "busy"
  readonly property bool pinned: settingsConsumer?.panelPinned ?? false
  readonly property bool showToolActivity: settingsConsumer?.showToolActivity ?? false
  property var sessionList: []
  property bool sessionsLoaded: false
  readonly property string hermesIconPath: pluginApi?.pluginDir ? "file://" + pluginApi.pluginDir + "/assets/hermes-icon.png" : ""
  readonly property string status: bridgeOnline ? (hermes.status || "unknown") : "offline"
  readonly property string modelLabel: {
    var provider = modelSummary.provider || hermes.provider || cfg.defaultProvider || "";
    var model = modelSummary.name || hermes.model || cfg.defaultModel || "";
    if (provider && model) return provider + " / " + model;
    return model || provider || (pluginApi?.tr("panel.noModel"));
  }
  readonly property string activityLabel: {
    var count = activity.tool_events || 0;
    if (count === 0) return "";
    var running = activity.running_tools || 0;
    var last = activity.last_tool || "tool";
    if (running > 0) return String(running) + " " + (pluginApi?.tr("panel.backgroundRunning"));
    return String(count) + " " + (pluginApi?.tr("panel.backgroundActions")) + ", " + (pluginApi?.tr("panel.lastAction")) + ": " + last;
  }

  readonly property var geometryPlaceholder: panelContainer
  property real contentPreferredWidth: Math.min(1040 * Style.uiScaleRatio, Math.max(780 * Style.uiScaleRatio, width * 0.5))
  property real contentPreferredHeight: Math.max(640 * Style.uiScaleRatio, height - Style.margin2L)
  readonly property bool allowAttach: false
  readonly property bool panelAnchorRight: true
  readonly property bool panelAnchorTop: true
  readonly property bool panelAnchorBottom: true

  anchors.fill: parent

  function statusColor() {
    switch (root.status) {
      case "offline": return AtmoColor.mError;
      case "attention": return "#f59e0b";
      case "degraded": return "#f97316";
      case "error": return AtmoColor.mError;
      default: return AtmoColor.mPrimary;
    }
  }

  function statusText() {
    switch (root.status) {
      case "offline": return pluginApi?.tr("status.offline");
      case "idle": return pluginApi?.tr("status.idle");
      case "busy": return pluginApi?.tr("status.busy");
      case "attention": return pluginApi?.tr("status.attention");
      case "degraded": return pluginApi?.tr("status.degraded");
      case "error": return pluginApi?.tr("status.error");
      default: return pluginApi?.tr("status.unknown");
    }
  }

  function sendComposerPrompt() {
    var text = composer.text.trim();
    if (text === "") return;
    if (root.mainInstance?.sendPrompt(text, pluginApi?.settingsContext)) composer.text = "";
  }

  function setPinned(value) {
    const api = pluginApi;
    if (!api?.settingsContext.current()) return;
    const life = _lifetime;
    api.pluginSettings.panelPinned = value;
    api.saveSettings(function(result) {
      if (life.alive && api.settingsContext.current() && ["saved","nothing_to_save"].includes(result?.status) && result.publicationState === "known")
        root.mainInstance?.setPinnedPanelRequested(value, api);
    });
  }

  function closePanel() {
    if (root.pinned) {
      root.mainInstance?.closePinnedPanel(pluginApi?.settingsContext);
      return;
    }
    root.pluginApi?.closePanel(root.pluginApi?.panelOpenScreen);
  }

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      anchors {
        fill: parent
        margins: Style.marginL
      }
      spacing: Style.marginM

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginM

        Item {
          Layout.preferredWidth: Style.baseWidgetSize
          Layout.preferredHeight: Style.baseWidgetSize
          Layout.alignment: Qt.AlignVCenter

          Components.HermesAvatar {
            anchors.fill: parent
            iconPath: root.hermesIconPath
            fallbackIcon: "sparkles"
            statusColor: root.statusColor()
            iconSize: Style.fontSizeXL
            dotSize: 9 * Style.uiScaleRatio
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.marginXXS

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.marginS

            NText {
              text: pluginApi?.tr("panel.title")
              pointSize: Style.fontSizeL
              font.weight: Style.fontWeightBold
              color: AtmoColor.mOnSurface
              Layout.fillWidth: true
              elide: Text.ElideRight
            }

            NText {
              text: root.statusText()
              pointSize: Style.fontSizeS
              font.weight: Style.fontWeightSemiBold
              color: root.statusColor()
            }
          }

          NText {
            text: root.modelLabel
            pointSize: Style.fontSizeS
            color: AtmoColor.mOnSurfaceVariant
            elide: Text.ElideRight
            Layout.fillWidth: true
          }
        }

        NButton {
          text: root.pinned ? (pluginApi?.tr("panel.unpin")) : (pluginApi?.tr("panel.pin"))
          icon: root.pinned ? "pinned-off" : "pin"
          onClicked: root.setPinned(!root.pinned)
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: "history"
          tooltipText: pluginApi?.tr("panel.sessions")
          onClicked: {
            var btn = this;
            const life = root._lifetime;
            const api = root.pluginApi;
            root.mainInstance?.listSessions(function(list) {
              if (!life.alive || !api?.settingsContext.current()) return;
              root.sessionList = list;
              root.sessionsLoaded = true;
              sessionPopup.openNear(btn);
            }, api?.settingsContext);
          }
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: "close"
          tooltipText: pluginApi?.tr("panel.close")
          onClicked: root.closePanel()
        }
      }

      Components.ApprovalCard {
        pluginApi: root.pluginApi
        approval: root.approval
        onApprove: function(all) {
          if (mainInstance) mainInstance.respondApproval("approved", all, pluginApi?.settingsContext);
        }
        onDeny: function() {
          if (mainInstance) mainInstance.respondApproval("denied", false, pluginApi?.settingsContext);
        }
      }

      Rectangle {
        visible: root.activityLabel !== "" && (root.showToolActivity || root.isBusy)
        Layout.fillWidth: true
        implicitHeight: activityRow.implicitHeight + Style.margin2S
        radius: Style.radiusS
        color: AtmoColor.mSurfaceVariant

        RowLayout {
          id: activityRow
          anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
            leftMargin: Style.marginS
            rightMargin: Style.marginS
          }
          spacing: Style.marginS

          AtmoIcon {
            icon: root.isBusy ? "loader" : "activity"
            pointSize: Style.fontSizeS
            color: AtmoColor.mOnSurfaceVariant
          }

          NText {
            text: root.activityLabel
            pointSize: Style.fontSizeS
            color: AtmoColor.mOnSurfaceVariant
            elide: Text.ElideRight
            Layout.fillWidth: true
          }
        }
      }

      Rectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: Style.radiusS
        color: AtmoColor.mSurface

        ScrollView {
          id: transcriptScroll
          anchors.fill: parent
          anchors.margins: Style.marginM
          clip: true

          ColumnLayout {
            id: transcriptLayout
            width: Math.max(transcriptScroll.availableWidth, 1)
            spacing: Style.marginS

            ColumnLayout {
              visible: root.messages.length === 0
              Layout.fillWidth: true
              spacing: Style.marginS

              AtmoIcon {
                icon: root.bridgeOnline ? "message-circle" : "power"
                pointSize: Style.fontSizeXXL
                color: AtmoColor.mOnSurfaceVariant
                Layout.alignment: Qt.AlignHCenter
              }

              NText {
                text: root.bridgeOnline ? (pluginApi?.tr("panel.noSession")) : (pluginApi?.tr("panel.bridgeOffline"))
                pointSize: Style.fontSizeM
                color: AtmoColor.mOnSurfaceVariant
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                Layout.fillWidth: true
              }
            }

            Repeater {
              model: root.messages

              delegate: Components.MessageBubble {
                pluginApi: root.pluginApi
                message: modelData
              }
            }
          }
        }
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NButton {
          text: pluginApi?.tr("panel.newSession")
          icon: "plus"
          onClicked: mainInstance?.createSession(pluginApi?.settingsContext)
        }

        NButton {
          text: pluginApi?.tr("panel.reset")
          icon: "close"
          outlined: true
          enabled: root.messages.length > 0
          onClicked: mainInstance?.createSession(pluginApi?.settingsContext)
        }

        NTextInput {
          id: composer
          tooltipApi: root.pluginApi
          Layout.fillWidth: true
          placeholderText: pluginApi?.tr("panel.placeholder")
          enabled: root.bridgeOnline
          Keys.onReturnPressed: root.sendComposerPrompt()
        }

        NButton {
          text: root.isBusy ? (pluginApi?.tr("panel.interrupt")) : (pluginApi?.tr("panel.send"))
          icon: root.isBusy ? "octagon" : "send"
          enabled: root.bridgeOnline && (root.isBusy || composer.text.trim() !== "")
          onClicked: {
            if (root.isBusy) {
              mainInstance?.interrupt(pluginApi?.settingsContext);
            } else {
              root.sendComposerPrompt();
            }
          }
        }
      }
    }
  }

  Connections {
    target: mainInstance
    enabled: mainInstance !== null
    function onStateChanged() {
      scrollTimer.restart();
    }
  }

  Timer {
    id: scrollTimer
    interval: 100
    repeat: false
    onTriggered: {
      const flickable = transcriptScroll.contentItem;
      if (flickable && "contentY" in flickable && "contentHeight" in flickable)
        flickable.contentY = Math.max(0, flickable.contentHeight - transcriptScroll.height);
    }
  }

  Component.onCompleted: {
    mainInstance?.refreshState(pluginApi?.settingsContext);
  }

  Components.SessionPopup {
    id: sessionPopup
    pluginApi: root.pluginApi
    mainInstance: root.mainInstance
    screen: root.pluginApi?.panelOpenScreen
    sessions: root.sessionList
    onSessionSelected: function(sid) {
      root.mainInstance?.resumeSession(sid, pluginApi?.settingsContext);
    }
  }
}
