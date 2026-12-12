pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Widgets
import "LibraryFeedback.js" as LibraryFeedback

Rectangle {
  id: root

  required property var theme
  required property var tr
  required property var plugin
  required property var status
  required property var actions
  required property var detachedFeedback
  required property bool active
  readonly property real uiScale: theme.uiScaleRatio
  readonly property bool busy: status.busy || !!actionRequest
  readonly property bool fileItem: plugin.kind === "file"
  property var historyRequest: null
  property var actionRequest: null
  property bool needsHistory: false
  property var versions: []
  property string historyError: ""
  property string feedback: ""
  property bool confirming: false
  property string naming: ""
  signal conflictRequested()

  objectName: "libraryCard:" + plugin.pluginId
  implicitHeight: cardBody.implicitHeight
  color: theme.mSurface
  radius: theme.radiusM
  border.width: theme.borderS
  border.color: theme.mOutline
  clip: true

  function queueHistory() {
    if (!active)
      return;
    historyRequest = null;
    needsHistory = true;
    Qt.callLater(root.loadHistory);
  }

  function loadHistory() {
    if (!active || !needsHistory || status.busy || status.cleanup)
      return;
    needsHistory = false;
    const request = {};
    historyRequest = request;
    actions.history(plugin.pluginId, () => {}).then(result => root?.settleHistory(request, result));
  }

  function settleHistory(request, result) {
    if (historyRequest !== request)
      return;
    historyRequest = null;
    historyError = result.ok ? "" : LibraryFeedback.failureMessage(tr);
    if (result.ok)
      versions = result.value;
  }

  function runAction(action, args) {
    if (busy)
      return;
    const request = {};
    const fallback = detachedFeedback;
    const translate = tr;
    actionRequest = request;
    feedback = "";
    actions[action](plugin.pluginId, ...args, notice => {
      const display = LibraryFeedback.forDisplay(notice, translate);
      if (root && root.visible && root.actionRequest === request)
        root.feedback = display.description || "";
      else
        fallback(display);
    }).then(result => {
      if (root && root.visible && root.actionRequest === request)
        root.settleAction(request, action, result);
    });
  }

  function settleAction(request, action, result) {
    if (actionRequest !== request)
      return;
    actionRequest = null;
    if (!result.ok) {
      feedback = LibraryFeedback.actionFailure(result, tr);
    } else if (action === "rename") {
      naming = "";
    } else if (action === "clear") {
      confirming = false;
    }
  }

  onActiveChanged: {
    if (active) {
      queueHistory();
    } else {
      historyRequest = null;
      needsHistory = false;
      versions = [];
      historyError = "";
    }
  }

  onVisibleChanged: {
    if (!visible) {
      actionRequest = null;
      confirming = false;
      naming = "";
      feedback = "";
    }
  }

  onBusyChanged: if (!busy && needsHistory) Qt.callLater(root.loadHistory)
  Component.onCompleted: queueHistory()

  ColumnLayout {
    id: cardBody
    width: parent.width
    spacing: 0

    ColumnLayout {
      Layout.fillWidth: true
      Layout.margins: root.theme.marginL
      Layout.bottomMargin: root.theme.marginS
      spacing: root.theme.margin2S

      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginS

        AtmoIcon {
          visible: root.fileItem
          icon: "file"
          color: root.theme.mOnSurface
        }

        Text {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: root.plugin.name
          textFormat: Text.PlainText
          elide: Text.ElideRight
          color: root.theme.mOnSurface
          font.pixelSize: 15 * root.uiScale
          font.weight: root.theme.fontWeightSemiBold
        }
      }

      Text {
        objectName: "libraryInstalled"
        Layout.fillWidth: true
        text: root.fileItem ? root.plugin.folder : root.tr(root.plugin.source ? "panel.installed" : "library.installed-version", root.plugin)
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.theme.mOnSurfaceVariant
        font.pixelSize: 12 * root.uiScale
      }

      Text {
        objectName: "libraryNativeStatus"
        Layout.fillWidth: true
        visible: text !== ""
        text: !root.status.enabled ? root.tr("library.disabled")
          : root.status.forked && !root.status.serving ? root.tr("library.installed-active") : ""
        color: root.theme.mOnSurface
        elide: Text.ElideRight
        font.pixelSize: 12 * root.uiScale
      }
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.margins: root.theme.marginL
      visible: !!root.status.conflict
      implicitHeight: waiting.implicitHeight + 2 * root.theme.marginM
      radius: root.theme.radiusS
      border.width: root.theme.borderS
      border.color: Qt.alpha(root.theme.mStandout, 0.35)
      color: Qt.alpha(root.theme.mStandout, 0.12)

      GridLayout {
        id: waiting
        anchors.fill: parent
        anchors.margins: root.theme.marginM
        columnSpacing: root.theme.marginS
        rowSpacing: root.theme.marginS
        columns: width >= waitingVersion.implicitWidth + columnSpacing + resolve.implicitWidth ? 2 : 1

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          Layout.alignment: Qt.AlignVCenter
          spacing: root.theme.marginS

          Text {
            id: waitingVersion
            Layout.fillWidth: true
            objectName: "libraryWaitingVersion"
            visible: !root.fileItem
            text: root.tr("library.waiting", {version: root.status.conflict?.upstreamVersion ?? ""})
            elide: Text.ElideRight
            color: root.theme.mStandout
            font.pixelSize: 13 * root.uiScale
          }

          Text {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: root.status.conflict?.duringWrite ? root.tr("conflict.exchange-title", {plugin: root.plugin.name})
              : root.fileItem ? root.tr("library.disk-detail", {file: root.plugin.name}) : root.tr("library.waiting-detail")
            wrapMode: Text.Wrap
            color: root.theme.mOnSurface
            font.pixelSize: 13 * root.uiScale
          }

          Text {
            Layout.fillWidth: true
            visible: root.fileItem && !!root.status.conflict?.renewed
            text: root.tr("conflict.disk-changed")
            wrapMode: Text.Wrap
            color: root.theme.mOnSurfaceVariant
            font.pixelSize: root.theme.fontSizeS
          }
        }

        EditorAction {
          id: resolve
          objectName: "libraryResolve"
          Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
          Layout.maximumWidth: Math.min(implicitWidth, waiting.width)
          theme: root.theme
          compact: true
          emphasized: true
          accent: root.theme.mStandout
          text: root.tr(root.status.conflict?.waiting ? "library.resume" : "library.resolve")
          enabled: !root.busy && !root.status.cleanup && !root.status.conflict?.missing && !root.status.readFailed
          onClicked: root.conflictRequested()
        }
      }
    }

    Repeater {
      model: root.status.forked && !root.status.cleanup ? root.versions : []

      delegate: LibraryVersion {
        id: revision
        required property var modelData
        Layout.fillWidth: true
        theme: root.theme
        tr: root.tr
        version: modelData
        desktop: version.current && root.status.enabled
        currentLabel: root.tr(root.fileItem ? "library.in-file" : "library.on-desktop")
        naming: root.naming === version.commit
        canRename: !root.busy
        canRestore: !root.busy && !root.status.conflict && !root.status.writeBlocked && !version.current
        onRenameRequested: root.naming = version.commit
        onNameDismissed: root.naming = ""
        onNameSubmitted: name => root.runAction("rename", [version.commit, name])
        onRestoreRequested: root.runAction("restore", [version.commit])
      }
    }

    Text {
      Layout.fillWidth: true
      Layout.leftMargin: root.theme.marginL
      Layout.rightMargin: root.theme.marginL
      visible: root.fileItem && !!root.status.conflict
      text: visible ? root.tr("editor.file-resolve-first") : ""
      color: root.theme.mOnSurfaceVariant
      font.pixelSize: root.theme.fontSizeS
      wrapMode: Text.Wrap
    }

    Text {
      Layout.fillWidth: true
      Layout.margins: root.theme.marginL
      visible: text !== ""
      objectName: "libraryFeedback"
      text: root.feedback || root.historyError
        || ((root.needsHistory || root.historyRequest) && !root.versions.length ? root.tr("library.history-loading") : "")
      wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      color: root.theme.mOnSurface
      font.pixelSize: 13 * root.uiScale
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: root.theme.borderS
      color: root.theme.mOutline
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.margins: root.theme.marginL
      spacing: root.theme.marginS

      Text {
        Layout.fillWidth: true
        objectName: "libraryConfirmText"
        visible: root.confirming
        text: root.fileItem ? root.tr("library.confirm-forget", {file: root.plugin.name}) : root.tr("library.confirm-clear")
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        color: root.theme.mOnSurface
        font.pixelSize: 13 * root.uiScale
      }

      RowLayout {
        Layout.alignment: Qt.AlignRight
        spacing: root.theme.marginS

        EditorAction {
          objectName: "libraryRetry"
          visible: root.status.paused && !root.confirming && !root.status.cleanup
          enabled: !root.busy
          theme: root.theme
          compact: true
          outlined: true
          text: root.tr("panel.retry-update")
          onClicked: root.runAction("retry", [])
        }

        EditorAction {
          objectName: "libraryCancelClear"
          visible: root.confirming
          enabled: !root.busy
          theme: root.theme
          compact: true
          outlined: true
          text: root.tr("actions.cancel")
          onClicked: root.confirming = false
        }

        EditorAction {
          objectName: "libraryClear"
          visible: root.status.forked || root.confirming
          enabled: !root.busy
          theme: root.theme
          compact: true
          outlined: true
          ink: root.theme.mError
          outline: root.theme.mError
          text: root.tr(root.fileItem ? "library.forget" : root.confirming ? "library.discard" : "library.clear")
          onClicked: root.confirming ? root.runAction("clear", []) : root.confirming = true
        }

        EditorAction {
          objectName: "libraryCreateHistory"
          visible: !root.status.forked && !root.confirming
          enabled: !root.busy && root.status.enabled
          theme: root.theme
          compact: true
          outlined: true
          text: root.tr("library.start-history")
          onClicked: root.runAction("fork", [])
        }
      }
    }
  }
}
