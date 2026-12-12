pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "ConflictDrafts.js" as Drafts

FocusScope {
  id: root

  required property var theme
  required property var tr
  required property var session
  required property var status
  required property var actions
  required property var detachedFeedback
  required property Item tabSeat
  required property Item footerSeat
  signal dismissed()
  readonly property var current: status?.conflict?.incomingTip === session?.tip ? status?.conflict : null
  readonly property bool diskConflict: session.kind === "file"
  readonly property bool endedByDeletion: diskConflict && !!status?.missing
  readonly property var files: current?.files ?? []
  readonly property real uiScale: theme.uiScaleRatio
  readonly property color mineTint: theme.mPrimary
  readonly property color incomingTint: "#75ad90"
  readonly property var lifetime: ({valid: true})
  readonly property var drafts: new Map()
  property var fileRequest: null
  property var draft: null
  property int changeSerial: 0
  property bool working: false
  property string feedback: ""
  readonly property bool idle: !!current && !current.waiting && !working && !status?.busy
  readonly property string countKey: files.length === 1 ? "conflict.one-file-left" : "conflict.files-left"

  objectName: "playgroundConflictEditor"

  function sync() {
    if (root.current && root.idle && !root.files.includes(root.fileRequest?.file))
      root.selectFile(root.files[0]);
  }

  function selectFile(file) {
    if (file === root.fileRequest?.file)
      return;
    const ticket = {session: root.session, file};
    const life = root.lifetime;
    root.fileRequest = file ? ticket : null;
    root.draft = file ? root.drafts.get(file) ?? null : null;
    root.feedback = "";
    viewport.contentY = 0;
    if (!file || root.draft)
      return;
    root.actions.inspect(ticket.session.key, ticket.session.tip, file).then(receipt => {
      if (!life.valid || root.fileRequest !== ticket || root.session !== ticket.session || !root.current)
        return;
      if (!receipt.ok) {
        root.feedback = root.wording("read-failed");
        return;
      }
      root.draft = Drafts.draft(receipt.value);
      root.drafts.set(file, root.draft);
    });
  }

  function wording(key) {
    if (root.current?.duringWrite && ["title", "take-incoming", "incoming"].includes(key))
      return "conflict.exchange-" + key;
    return "conflict." + (root.diskConflict ? "disk-" : "") + key;
  }

  function run(action, failure, closes, file, text) {
    const ticket = root.fileRequest;
    const identity = root.session;
    const life = root.lifetime;
    const detached = root.detachedFeedback;
    const args = [identity.key, identity.tip];
    if (file !== undefined)
      args.push(file, text);
    args.push(request => {
      if (!life.valid)
        detached(request);
    });
    root.feedback = "";
    root.working = true;
    root.actions[action](...args).then(receipt => {
      if (!life.valid || root.session !== identity || root.fileRequest !== ticket)
        return;
      root.working = false;
      if (!receipt.ok) {
        root.feedback = failure;
      } else if (closes || (action === "resume" && !root.current)) {
        root.dismissed();
      } else if (file !== undefined) {
        root.drafts.delete(file);
        root.sync();
      }
    });
  }

  function resolve(text) {
    if (root.idle && root.fileRequest && text !== undefined)
      root.run("resolve", root.wording("save-failed"), false, root.fileRequest.file, text);
  }

  function saveChoices() {
    if (!root.diskConflict || !root.fileRequest)
      return;
    const life = root.lifetime;
    const file = root.fileRequest;
    root.actions.saveChoices(root.session.key, root.session.tip, file.file, Drafts.choices(root.draft)).then(result => {
      if (life.valid && file === root.fileRequest && !result.ok)
        root.feedback = root.wording("save-failed");
    });
  }

  function choose(index, side) {
    root.draft.choices.set(index, side);
    ++root.changeSerial;
    root.saveChoices();
    root.resolve(Drafts.resolution(root.draft));
  }

  function editChoice(index, side, value) {
    Drafts.edit(root.draft, index, side, value);
    root.saveChoices();
  }

  function finish() {
    if (root.files.length) {
      root.feedback = "conflict.incomplete";
      return;
    }
    root.run("finish", root.wording("finish-failed"), true);
  }

  function dispose() {
    root.lifetime.valid = false;
    root.destroy();
  }

  onIdleChanged: Qt.callLater(root.sync)
  onEndedByDeletionChanged: if (endedByDeletion) Qt.callLater(root.dismissed)
  Component.onCompleted: root.sync()
  Component.onDestruction: lifetime.valid = false

  RowLayout {
    parent: root.tabSeat
    visible: root.visible
    anchors.fill: parent
    anchors.leftMargin: root.theme.marginXL
    anchors.rightMargin: root.theme.marginS
    spacing: root.theme.marginS

    Text {
      Layout.maximumWidth: implicitWidth
      Layout.minimumWidth: 0
      elide: Text.ElideRight
      text: root.tr("library.resolve")
      color: root.theme.mOnSurface
      font.pixelSize: root.theme.fontSizeS
      font.weight: root.theme.fontWeightSemiBold
    }

    ListView {
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.preferredHeight: 0
      orientation: ListView.Horizontal
      boundsBehavior: Flickable.StopAtBounds
      clip: true
      spacing: root.theme.margin2S
      model: root.files
      currentIndex: root.files.indexOf(root.fileRequest?.file)
      delegate: Item {
        id: tab
        required property string modelData
        width: Math.min(button.implicitWidth, ListView.view.width)
        height: ListView.view.height
        readonly property bool selected: modelData === root.fileRequest?.file

        EditorAction {
          id: button
          objectName: "conflictFileTab"
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width
          theme: root.theme
          text: tab.modelData
          ink: tab.selected ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
          enabled: root.idle
          onClicked: root.selectFile(tab.modelData)
        }

        Rectangle {
          anchors.bottom: parent.bottom
          width: parent.width
          height: 2 * root.theme.borderS
          color: root.theme.mPrimary
          visible: tab.selected
        }
      }
    }
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: 0

    Rectangle {
      Layout.fillWidth: true
      color: Qt.alpha(root.theme.mStandout, 0.12)
      implicitHeight: bannerColumn.implicitHeight

      ColumnLayout {
        id: bannerColumn
        anchors.fill: parent
        spacing: 0

        GridLayout {
          id: banner
          Layout.fillWidth: true
          Layout.leftMargin: root.theme.marginXL
          Layout.rightMargin: root.theme.marginXL
          Layout.topMargin: root.theme.marginM
          Layout.bottomMargin: root.theme.marginM
          columnSpacing: root.theme.marginL
          rowSpacing: root.theme.marginS
          columns: wholeFileActions.visible && width >= copy.Layout.preferredWidth + columnSpacing + wholeFileActions.implicitWidth ? 2 : 1

          ColumnLayout {
            id: copy
            objectName: "conflictBannerCopy"
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: title.implicitWidth
            Layout.minimumWidth: 0
            spacing: root.theme.marginS

            Text {
              id: title
              Layout.fillWidth: true
              objectName: "conflictBannerTitle"
              text: root.tr(root.wording("title"), {plugin: root.session?.name ?? ""})
              textFormat: Text.PlainText
              elide: Text.ElideRight
              color: root.theme.mOnSurface
              font.pixelSize: 13 * root.uiScale
              font.weight: root.theme.fontWeightSemiBold
            }

            Text {
              Layout.fillWidth: true
              text: root.tr(!root.diskConflict && root.current?.waiting ? "library.waiting-detail" : root.wording("detail"))
              wrapMode: Text.Wrap
              color: root.theme.mOnSurfaceVariant
              font.pixelSize: 13 * root.uiScale
            }
          }

          RowLayout {
            id: wholeFileActions
            objectName: "conflictWholeFileActions"
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            Layout.maximumWidth: Math.min(implicitWidth, banner.width)
            visible: !!root.draft || !!root.current?.waiting
            spacing: root.theme.margin2S

            EditorAction {
              objectName: "conflictKeepMine"
              visible: !!root.draft
              theme: root.theme
              compact: true
              outlined: true
              ink: root.theme.mOnSurface
              text: root.tr("conflict.keep-mine")
              enabled: root.idle
              onClicked: root.resolve(root.draft.file.mine)
            }

            EditorAction {
              objectName: "conflictTakeIncoming"
              visible: !!root.draft
              theme: root.theme
              compact: true
              outlined: true
              ink: root.theme.mOnSurface
              text: root.tr(root.wording("take-incoming"))
              enabled: root.idle
              onClicked: root.resolve(Drafts.wholeIncoming(root.draft.file))
            }

            EditorAction {
              visible: !!root.draft?.file.parts && root.draft.file.parts.every(part => part.text !== undefined)
              theme: root.theme
              compact: true
              outlined: true
              ink: root.theme.mOnSurface
              text: root.tr("conflict.use-this")
              enabled: root.idle
              onClicked: root.resolve(Drafts.resolution(root.draft))
            }

            EditorAction {
              objectName: "conflictResume"
              visible: !!root.current?.waiting
              theme: root.theme
              emphasized: true
              compact: true
              text: root.tr("library.resume")
              enabled: !root.working && !root.status?.busy
              onClicked: root.run("resume", root.wording("resume-failed"), false)
            }
          }
        }

        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: root.theme.borderS
          color: Qt.alpha(root.theme.mStandout, 0.35)
        }
      }
    }

    Flickable {
      id: viewport
      objectName: "conflictSourceViewport"
      Layout.fillWidth: true
      Layout.fillHeight: true
      contentWidth: width
      contentHeight: source.implicitHeight
      boundsBehavior: Flickable.StopAtBounds
      clip: true
      ScrollBar.vertical: ScrollBar {}

      ColumnLayout {
        id: source
        width: viewport.width
        spacing: 0

        Text {
          Layout.fillWidth: true
          Layout.margins: root.theme.marginL
          visible: !root.draft && !root.feedback && !!root.fileRequest
          text: root.tr("editor.source-loading")
          elide: Text.ElideRight
          color: root.theme.mOnSurfaceVariant
          font.pixelSize: root.theme.fontSizeS
        }

        Repeater {
          model: root.draft ? Drafts.parts(root.draft.file) : []
          delegate: ColumnLayout {
            id: region
            required property var modelData
            required property int index
            readonly property var fileDraft: root.draft
            spacing: 0
            Layout.fillWidth: true

            Repeater {
              model: Drafts.regionSides(region.modelData)
              delegate: ConflictSource {
                required property string modelData
                readonly property bool mine: modelData === "mine"
                Layout.fillWidth: true
                theme: root.theme
                tr: root.tr
                heading: modelData === "text" ? "" : root.tr(mine ? "conflict.yours" : root.wording("incoming"))
                source: region.fileDraft ? Drafts.content(region.fileDraft, region.index, modelData) : ""
                tint: mine ? root.mineTint : root.incomingTint
                chosen: root.changeSerial >= 0 && region.fileDraft?.choices.get(region.index) === modelData
                available: root.idle
                onUsed: root.choose(region.index, modelData)
                onEdited: value => root.editChoice(region.index, modelData, value)
              }
            }
          }
        }
      }
    }

  }

  ColumnLayout {
    parent: root.footerSeat
    visible: root.visible
    Layout.fillWidth: true
    Layout.margins: root.theme.marginL
    Layout.leftMargin: root.theme.marginXL
    Layout.rightMargin: root.theme.marginXL
    spacing: root.theme.marginS

    Text {
      Layout.fillWidth: true
      visible: !!root.feedback || (!root.current && !root.working)
      objectName: "conflictFeedback"
      text: visible ? root.tr(root.feedback || root.wording("changed")) : ""
      wrapMode: Text.WordWrap
      color: root.theme.mError
      font.pixelSize: root.theme.fontSizeS
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: root.theme.marginS

      Text {
        Layout.fillWidth: true
        objectName: "conflictFileCount"
        text: !root.current ? "" : root.current.waiting
          ? root.tr(root.diskConflict ? "library.disk-waiting" : "library.waiting", {version: root.current.upstreamVersion})
          : root.tr(root.countKey, {count: root.files.length})
        elide: Text.ElideRight
        color: root.theme.mOnSurfaceVariant
        font.pixelSize: 13 * root.uiScale
      }

      EditorAction {
        objectName: "conflictCancel"
        theme: root.theme
        outlined: true
        ink: root.theme.mOnSurface
        text: root.tr("actions.cancel")
        enabled: !root.working && !root.status?.busy
        onClicked: root.idle ? root.run("cancel", root.wording("cancel-failed"), true) : root.dismissed()
      }

      EditorAction {
        objectName: "conflictFinish"
        theme: root.theme
        emphasized: true
        visible: !!root.current && !root.current.waiting
        text: root.tr("conflict.finish")
        enabled: root.idle && !root.status?.readFailed
        onClicked: root.finish()
      }
    }
  }
}
