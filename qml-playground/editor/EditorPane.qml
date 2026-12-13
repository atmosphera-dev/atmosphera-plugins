pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import qs.Widgets
import "Documents.js" as Documents
import "DrawerState.js" as Drawer
import "CardState.js" as Card
import "ValuePresentation.js" as Values
import "ConflictSessions.js" as ConflictSessions
import "LibraryFeedback.js" as LibraryFeedback
import "../Preview.js" as Preview

Item {
  id: root

  required property var theme
  required property string colourScheme
  required property var tr
  required property bool hasWorkspacePlugins
  required property var documentState
  readonly property var tabs: documentState.tabs
  readonly property int openedIndex: Documents.activeIndex(documentState)
  required property var fileList
  required property var isDirty
  required property string draftStatus
  required property bool canApply
  property string fileNotice: ""
  property string operationNotice: ""
  property var resumeRequest: null
  readonly property string notice: operationNotice || fileNotice
  property string fileRefusal: ""
  readonly property bool neighbourTab: document?.kind === "neighbour"
  property bool fileUsesApi: false
  property var pluginApiLines: []
  readonly property string fileNoticeKind: Preview.fileNoticeKind(notice, neighbourTab, document?.fileItem && fileRefusal, fileUsesApi)
  property string applyError: ""
  required property var diagnostics
  required property string diagnosticIdentity
  property var reachedDiagnosticNeighbour: null
  property var partValues
  property int inspectionRevision: 0
  readonly property var diagnostic: Preview.diagnostic(diagnostics, document?.file, reachedDiagnosticNeighbour)
  required property var libraryCatalog
  required property var libraryStatus
  required property var libraryActions
  required property var conflictActions
  required property var detachedFeedback
  property var drawer: Drawer.drawerAfter(null, {kind: "reset"})
  readonly property bool libraryOpen: drawer.view === "library"
  readonly property var details: drawer.details
  property var detailsModel: null
  property var detailsMethods: []
  property string detailsCopied: ""
  property ConflictEditor activeConflict: null
  readonly property var conflictEditors: new Map()
  readonly property string conflictKey: activeConflict?.session.key ?? ""
  readonly property var document: tabs[openedIndex] ?? null
  readonly property string highlightLocation: activeConflict || libraryOpen || fileList ? "" : codeEditor.highlightLocation
  readonly property real uiScale: theme.uiScaleRatio
  property var pendingDiagnosticJump: null
  property var pendingInspectionJump: null
  signal tabRequested(string key, string file, string kind)
  signal tabClosed(string request)
  signal textEdited(string request, string text)
  signal applyRequested()
  signal openNeighbourRequested()
  signal colourSchemeRequested(string scheme)
  signal filesRequested()
  signal filesDismissed()
  signal fileRequested(string file)
  signal newFileRequested(string file)
  signal deleteFileRequested(string file)

  objectName: "playgroundEditorPane"

  onDocumentChanged: {
    if (details && document && document.key !== details.target.key)
      resetDrawer();
    else if (details)
      syncDetails();
    if (pendingDiagnosticJump) Qt.callLater(root.finishDiagnosticJump);
    if (pendingInspectionJump) {
      if (Documents.inspectionJumpState(document, pendingInspectionJump) === "cancel")
        pendingInspectionJump = null;
      else
        Qt.callLater(root.finishInspectionJump);
    }
  }
  onLibraryOpenChanged: codeEditor.closeCard(false, Card.closeReasons.drawer)
  onInspectionRevisionChanged: if (details) Qt.callLater(root.refreshDetails)
  onDiagnosticIdentityChanged: root.pendingDiagnosticJump = null
  onActiveConflictChanged: root.pendingDiagnosticJump = null

  Component.onDestruction: root.retireDetails()

  function openInspectionFile(link, ownerKey) {
    const key = link.pluginKey ?? ownerKey;
    if (!key)
      return;
    const requested = link.readOnly ? (link.pluginKey ? "reference" : "shell") : "source";
    root.pendingInspectionJump = null;
    root.tabRequested(key, link.file, requested);
    const kind = requested === "source" && root.neighbourTab ? "neighbour" : requested;
    const request = Documents.inspectionTarget(root.document, key, link.file, kind);
    if (request) {
      root.pendingInspectionJump = {key, kind, file: link.file, line: link.line, request};
      Qt.callLater(root.finishInspectionJump);
    }
  }

  function finishInspectionJump() {
    const jump = root.pendingInspectionJump;
    if (!jump)
      return;
    const state = Documents.inspectionJumpState(root.document, jump);
    if (state === "wait")
      return;
    root.pendingInspectionJump = null;
    if (state === "ready" && jump.line)
      codeEditor.jumpToLine(jump.line);
  }

  function activateDiagnostic() {
    if (!diagnosticStrip.enabled || !diagnosticStrip.visible)
      return;
    const error = root.diagnostic;
    const identity = root.diagnosticIdentity;
    const key = root.document.key;
    if (root.document.file === error.relativeFile) {
      codeEditor.jumpToLine(error.line);
      return;
    }
    root.tabRequested(key, error.relativeFile, "source");
    const request = Documents.diagnosticTarget(root.document, key, error);
    if (request && identity && root.diagnosticIdentity === identity) {
      root.pendingDiagnosticJump = {key, error, request, identity};
      Qt.callLater(root.finishDiagnosticJump);
    }
  }

  function finishDiagnosticJump() {
    const jump = root.pendingDiagnosticJump;
    if (!jump)
      return;
    if (root.diagnosticIdentity !== jump.identity || !Documents.sameTabToken(jump.request, Documents.diagnosticTarget(root.document, jump.key, jump.error))) {
      root.pendingDiagnosticJump = null;
      return;
    }
    if (root.document.text === undefined && !root.document.failed)
      return;
    root.pendingDiagnosticJump = null;
    if (codeEditor.visible)
      codeEditor.jumpToLine(jump.error.line);
  }

  function dismissFiles(keyboard) {
    root.filesDismissed();
    if (!filesButton.visible || !filesButton.enabled)
      return;
    const reason = keyboard ? Qt.ShortcutFocusReason : Qt.OtherFocusReason;
    filesButton.forceActiveFocus(reason);
    // Popup may already have restored active focus with a non-keyboard reason.
    filesButton.focusReason = reason;
  }

  function openLibrary() {
    root.filesDismissed();
    root.retireDetails();
    root.drawer = Drawer.drawerAfter(root.drawer, {kind: "library"});
    library.forceActiveFocus(Qt.OtherFocusReason);
  }

  function dismissLibrary(returnFocus) {
    if (!root.libraryOpen)
      return;
    root.resumeRequest = null;
    root.operationNotice = "";
    root.drawer = Drawer.drawerAfter(root.drawer, {kind: "close"});
    if (returnFocus && libraryButton.visible)
      libraryButton.forceActiveFocus(Qt.TabFocusReason);
  }

  function retireDetails() {
    detailsModel = null;
    detailsMethods = [];
    detailsCopied = "";
    detailsCopyTimer.stop();
  }

  function resetDrawer() {
    resumeRequest = null;
    operationNotice = "";
    retireDetails();
    drawer = Drawer.drawerAfter(drawer, {kind: "reset"});
  }

  function openDetails(target, folds, keyboard, markedKey) {
    if (!target)
      return;
    codeEditor.closeCard(false, Card.closeReasons.details);
    retireDetails();
    drawer = Drawer.drawerAfter(drawer, {kind: "details", target, folds, markedKey});
    detailsView.resetScroll();
    refreshDetails();
    Qt.callLater(root.revealDetailsPart);
    if (keyboard)
      Qt.callLater(detailsView.firstFocusRequested);
    if (markedKey)
      Qt.callLater(root.revealDetailsMember);
  }

  function revealDetailsPart() {
    if (details && body.codeInset)
      codeEditor.revealPart(details.target);
  }

  function revealDetailsMember() {
    const session = details;
    if (!session?.pendingReveal)
      return;
    drawer = Drawer.drawerAfter(drawer, {kind: "revealed", details: session});
    detailsView.memberRevealRequested(session.pendingReveal);
  }

  function dismissDetails() {
    retireDetails();
    drawer = Drawer.drawerAfter(drawer, {kind: "close"});
    codeEditor.focusSource();
  }

  function syncDetails() {
    const target = details?.target;
    if (!target)
      return;
    const text = tabs.find(tab => !tab.readOnly && tab.key === target.key && tab.file === target.file)?.text;
    if (typeof text !== "string" || text === target.text)
      return;
    updateDetails({target: Drawer.moveTarget(target, text)});
  }

  function updateDetails(patch) {
    drawer = Drawer.drawerAfter(drawer, {kind: "update", patch});
    refreshDetails();
  }

  function refreshDetails() {
    if (!details || !partValues)
      return;
    const target = details.target;
    const read = target.removed ? {state: "removed", part: {declaredType: detailsModel?.type}} : partValues(target.key, target.location, target);
    detailsModel = Values.present(read, target, {panel: true, folds: details.folds, filter: details.filter, visibleMethods: detailsMethods});
  }

  function refreshDetailsMethods(keys) {
    if (!details || keys.length === detailsMethods.length && keys.every((key, i) => key === detailsMethods[i]))
      return;
    detailsMethods = keys;
    Qt.callLater(root.refreshDetails);
  }

  function setDetailsFold(key, open) {
    updateDetails({folds: Card.toggleFold(details.folds, key, open)});
  }

  function activateDetailsRow(row) {
    if (row.link)
      openInspectionFile(row.link, details?.target.key);
    else if (row.fold && row.kind !== "method")
      setDetailsFold(row.key, !row.open);
    else if (row.copy != null) {
      Quickshell.clipboardText = row.copy;
      detailsCopied = row.key;
      detailsView.Accessible.announce("Copied");
      detailsCopyTimer.restart();
    }
  }

  Timer { interval: Card.refresh; repeat: true; running: !!root.details; onTriggered: root.refreshDetails() }
  Timer { id: detailsCopyTimer; interval: Card.copied; onTriggered: root.detailsCopied = "" }

  function refreshLibrary(key) {
    library.refreshRequested(key);
  }

  function openConflict(key, name) {
    const current = root.libraryStatus(key).conflict;
    if (!current)
      return;
    if (current.kind === "file" && current.waiting) {
      const request = {key, tip: current.incomingTip};
      root.resumeRequest = request;
      root.operationNotice = "";
      root.conflictActions.resume(key, current.incomingTip, root.detachedFeedback).then(result => {
        if (root.resumeRequest !== request)
          return;
        root.resumeRequest = null;
        root.operationNotice = LibraryFeedback.fileResumeNotice(result, name, root.tr);
        if (result.ok && root.libraryStatus(key).conflict?.incomingTip === current.incomingTip)
          root.showConflict(key, name, current);
      });
      return;
    }
    root.showConflict(key, name, current);
  }

  function showConflict(key, name, current) {
    root.resetDrawer();
    const editor = ConflictSessions.open(root.conflictEditors, {key, name, tip: current.incomingTip, kind: current.kind},
      session => conflictEditor.createObject(body, {session}));
    root.activeConflict = editor;
    editor?.forceActiveFocus(Qt.OtherFocusReason);
  }

  function showDocument() {
    root.pendingDiagnosticJump = null;
    root.activeConflict = null;
    root.dismissLibrary(false);
  }

  function dismissConflict(editor) {
    if (!ConflictSessions.release(root.conflictEditors, editor))
      return;
    if (root.activeConflict === editor) {
      root.activeConflict = null;
      if (libraryButton.visible)
        libraryButton.forceActiveFocus(Qt.OtherFocusReason);
    }
    editor.dispose();
  }

  function closeConflictViews() {
    root.activeConflict = null;
    ConflictSessions.releaseAll(root.conflictEditors, editor => editor.dispose());
  }

  component HistoryAction: EditorAction {
    theme: root.theme
    visible: !root.activeConflict
    Layout.alignment: Qt.AlignVCenter
  }

  ColumnLayout {
    visible: !root.document && !root.activeConflict
    anchors.centerIn: parent
    width: Math.min(parent.width - 2 * root.theme.margin2S, 460 * root.uiScale)
    spacing: root.theme.marginXL

    Image {
      Layout.alignment: Qt.AlignHCenter
      Layout.preferredWidth: Math.min(300 * root.uiScale, parent.width)
      Layout.preferredHeight: 200 * root.uiScale
      fillMode: Image.PreserveAspectFit
      source: Qt.resolvedUrl("workspace-guide.svg")
    }

    Text {
      Layout.fillWidth: true
      text: root.tr("editor.hero-title")
      horizontalAlignment: Text.AlignHCenter
      elide: Text.ElideRight
      color: root.theme.mOnSurface
      font.pixelSize: 24 * root.uiScale
      font.weight: root.theme.fontWeightSemiBold
    }

    Text {
      Layout.fillWidth: true
      objectName: "playgroundHeroSubtitle"
      text: root.tr(root.hasWorkspacePlugins ? "editor.hero-pick" : "editor.hero-empty")
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
      color: root.theme.mOnSurfaceVariant
      font.pixelSize: 15 * root.uiScale
    }
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: 0

    RowLayout {
      id: toolsBand
      objectName: "playgroundEditorTools"
      Layout.fillWidth: true
      Layout.fillHeight: false
      Layout.preferredHeight: 44 * root.uiScale
      spacing: 0
      readonly property real filesEnd: filesButton.x + filesButton.width

      HistoryAction {
        objectName: "playgroundUndo"
        Layout.leftMargin: root.theme.marginS
        iconName: "arrow-back-up"
        iconLabel: root.tr("editor.undo")
        enabled: codeEditor.canUndo
        onClicked: codeEditor.undo()
      }

      HistoryAction {
        objectName: "playgroundRedo"
        iconName: "arrow-forward-up"
        iconLabel: root.tr("editor.redo")
        enabled: codeEditor.canRedo
        onClicked: codeEditor.redo()
      }

      Item {
        id: sourceTabs
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: 0

        ListView {
          id: tabsView

          objectName: "playgroundSourceTabs"
          anchors.fill: parent
          visible: !root.activeConflict
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          orientation: ListView.Horizontal
          leftMargin: root.theme.marginS
          rightMargin: root.theme.marginS
          model: root.tabs.length
          currentIndex: root.openedIndex
          onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

          delegate: ColumnLayout {
            id: tabRow

            required property int index
            readonly property var row: root.tabs[index]
            readonly property bool selected: root.openedIndex === index
            height: tabsView.height
            width: Math.max(0, Math.min(implicitWidth, tabsView.width - 2 * root.theme.marginS))
            spacing: 0

            RowLayout {
              Layout.fillWidth: true
              Layout.fillHeight: true
              spacing: 0

              Button {
                id: tabButton

                readonly property bool engaged: hovered || down
                objectName: "playgroundSourceTab"
                Layout.fillWidth: true
                Layout.fillHeight: true
                leftPadding: root.theme.marginL
                rightPadding: root.theme.marginS
                text: tabRow.row ? Documents.label(root.tabs, tabRow.row) : ""
                hoverEnabled: true
                Accessible.role: Accessible.PageTab
                Accessible.selected: tabRow.selected
                onClicked: if (tabRow.row) root.tabRequested(tabRow.row.key, tabRow.row.file, tabRow.row.kind)

                contentItem: RowLayout {
                  spacing: root.theme.marginS

                  AtmoIcon {
                    visible: !!tabRow.row?.readOnly
                    icon: "lock"
                    color: tabButton.engaged ? root.theme.mOnHover : root.theme.mOnSurface
                  }

                  Rectangle {
                    objectName: "playgroundSourceTabDirty"
                    Layout.preferredWidth: 8 * root.uiScale
                    Layout.preferredHeight: Layout.preferredWidth
                    radius: width / 2
                    visible: !!tabRow.row && root.isDirty(tabRow.row)
                    color: root.theme.mStandout
                  }

                  Text {
                    Layout.fillWidth: true
                    text: tabButton.text
                    elide: Text.ElideRight
                    color: tabButton.engaged ? root.theme.mOnHover : root.theme.mOnSurface
                    font.pixelSize: 13 * root.uiScale
                    font.weight: tabRow.selected ? root.theme.fontWeightSemiBold : root.theme.fontWeightMedium
                  }
                }

                background: Rectangle {
                  color: tabButton.engaged ? root.theme.mHover : "transparent"
                  border.color: root.theme.mPrimary
                  border.width: tabButton.visualFocus ? root.theme.borderS : 0
                }
              }

              WindowIconButton {
                objectName: "playgroundCloseTab"
                theme: root.theme
                iconName: "x"
                label: root.tr("editor.close-file", {file: tabRow.row?.file ?? ""})
                onClicked: if (tabRow.row) root.tabClosed(tabRow.row.request)
              }
            }

            Rectangle {
              Layout.fillWidth: true
              Layout.preferredHeight: 2 * root.theme.borderS
              color: tabRow.selected ? root.theme.mPrimary : "transparent"
            }
          }
        }
      }

      CodeColourAction {
        visible: !root.activeConflict
        Layout.alignment: Qt.AlignVCenter
        Layout.rightMargin: root.theme.marginS
        theme: root.theme
        tr: root.tr
        scheme: root.colourScheme
        onSchemeRequested: scheme => root.colourSchemeRequested(scheme)
      }

      EditorAction {
        id: filesButton
        objectName: "playgroundFilesButton"
        visible: root.hasWorkspacePlugins && !root.document?.fileItem
        Layout.alignment: Qt.AlignVCenter
        Layout.rightMargin: root.theme.marginS
        theme: root.theme
        text: root.tr("editor.files")
        iconName: "files"
        ink: root.fileList ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
        onClicked: {
          root.dismissLibrary(false);
          root.filesRequested();
        }
      }

      EditorAction {
        id: libraryButton
        objectName: "playgroundLibraryButton"
        Layout.alignment: Qt.AlignVCenter
        Layout.rightMargin: root.theme.marginS
        theme: root.theme
        text: root.tr("library.title")
        iconName: "book"
        ink: root.libraryOpen ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
        onClicked: root.libraryOpen ? root.dismissLibrary(true) : root.openLibrary()
      }
    }

    Rectangle {
      visible: toolsBand.visible
      Layout.fillWidth: true
      Layout.preferredHeight: root.theme.borderS
      color: root.theme.mOutline
    }

    Rectangle {
      objectName: "playgroundFileRefusal"
      visible: !root.activeConflict && !!root.fileNoticeKind
      Layout.fillWidth: true
      implicitHeight: fileNoticeRow.implicitHeight + 2 * root.theme.marginM
      color: root.theme.mSurfaceVariant

      RowLayout {
        id: fileNoticeRow
        anchors.fill: parent
        anchors.leftMargin: root.theme.marginXL
        anchors.rightMargin: root.theme.marginXL
        anchors.topMargin: root.theme.marginM
        anchors.bottomMargin: root.theme.marginM
        spacing: root.theme.marginM

        AtmoIcon {
          Layout.alignment: Qt.AlignTop
          icon: "info-circle"
          color: root.theme.mOnSurfaceVariant
        }

        ColumnLayout {
          id: refusalCopy
          Layout.fillWidth: true
          spacing: root.theme.marginXS

          Text {
            Layout.fillWidth: true
            visible: root.fileNoticeKind === "refusal" || root.fileNoticeKind === "plugin-api"
            text: root.tr(root.fileNoticeKind === "plugin-api" ? "editor.file-plugin-api-title" : "editor.file-refusal-title")
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.theme.mOnSurface
            font.pixelSize: 13 * root.uiScale
            font.weight: root.theme.fontWeightSemiBold
          }

          Text {
            Layout.fillWidth: true
            text: root.notice || (root.fileNoticeKind === "neighbour"
              ? root.tr(root.document.file.endsWith(".qml") ? "editor.file-neighbour" : "editor.file-neighbour-script",
                {file: root.document.file, owner: root.document.plugin})
              : root.fileNoticeKind === "refusal" ? root.tr("editor.file-refusal-detail", {reason: root.tr(root.fileRefusal)})
              : root.fileNoticeKind === "plugin-api" ? root.tr("editor.file-plugin-api-detail") : "")
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: root.theme.mOnSurfaceVariant
            font.pixelSize: 13 * root.uiScale
          }
        }

        EditorAction {
          objectName: "playgroundOpenNeighbour"
          visible: root.fileNoticeKind === "neighbour" && root.document.file.endsWith(".qml")
          enabled: visible && !root.document.failed && root.document.text !== undefined
          theme: root.theme
          text: root.tr("editor.file-open-neighbour")
          onClicked: root.openNeighbourRequested()
        }
      }
    }

    Item {
      id: body
      readonly property real codeInset: Drawer.codeInset(root.drawer.view, width, detailsView.width, root.uiScale)
      Layout.fillWidth: true
      Layout.fillHeight: true

      Item {
        anchors.fill: parent
        visible: !root.activeConflict

        CodeEditor {
          id: codeEditor
          anchors.fill: parent
          anchors.rightMargin: body.codeInset
          theme: root.theme
          colourScheme: root.colourScheme
          documentState: root.documentState
          markedLines: root.pluginApiLines
          readPart: root.partValues
          inspectionRevision: root.inspectionRevision
          inspectionBlocked: !!root.activeConflict || !!root.fileList || !!root.document?.readOnly
          inspectionCover: root.libraryOpen ? library.width : root.details && !body.codeInset ? detailsView.width : 0
          pinnedTarget: root.details?.target ?? null
          inspectionGlyph: Component {
            ValueGlyphContent {
              id: glyphContent
              implicitWidth: pointSize
              implicitHeight: pointSize
              AtmoIcon {
                anchors.centerIn: parent
                applyUiScale: false
                icon: glyphContent.icon
                pointSize: glyphContent.pointSize
                color: glyphContent.color
              }
            }
          }
          visible: root.document?.text !== undefined
          diagnostic: root.diagnostic?.relativeFile === root.document?.file ? root.diagnostic : null
          diagnosticFocusTarget: diagnosticStrip.visible && diagnosticStrip.enabled ? diagnosticStrip : null
          onCodePressed: if (root.drawer.view !== "") root.resetDrawer()
          onTextEdited: (request, text) => root.textEdited(request, text)
          onInspectFileRequested: link => root.openInspectionFile(link, root.document?.key)
          onDetailsRequested: (target, folds, keyboard, markedKey) => root.openDetails(target, folds, keyboard, markedKey)
          onEscapeRequested: if (root.details) root.dismissDetails()
          onValueCopied: text => { Quickshell.clipboardText = text; }
        }

        Text {
          anchors.centerIn: parent
          width: Math.max(0, parent.width - 2 * root.theme.marginL)
          visible: !!root.document && root.document.text === undefined
          text: root.tr(root.document?.failed ? "editor.source-unavailable" : "editor.source-loading")
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
          color: root.theme.mOnSurfaceVariant
          font.pixelSize: 15 * root.uiScale
        }
      }

      LibraryDrawer {
        id: library
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        visible: root.libraryOpen
        theme: root.theme
        tr: root.tr
        catalog: root.libraryCatalog
        statusFor: root.libraryStatus
        actions: root.libraryActions
        detachedFeedback: root.detachedFeedback
        onDismissed: root.dismissLibrary(true)
        onConflictRequested: (key, name) => root.openConflict(key, name)
      }

      ValueDetails {
        id: detailsView
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        visible: !!root.details
        theme: root.theme
        tr: root.tr
        codeFont: codeEditor.codeFont
        glyph: codeEditor.inspectionGlyph
        model: root.detailsModel
        filterText: root.details?.filter ?? ""
        copiedKey: root.detailsCopied
        markedKey: root.details?.markedKey ?? ""
        onActivated: row => root.activateDetailsRow(row)
        onFoldRequested: (key, open) => root.setDetailsFold(key, open)
        onMethodsInView: keys => root.refreshDetailsMethods(keys)
        onFilterRequested: text => {
          root.detailsMethods = [];
          root.updateDetails({filter: text});
        }
        onDismissed: root.dismissDetails()
      }
    }

    DiagnosticButton {
      id: diagnosticStrip
      objectName: "playgroundDiagnostic"
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      horizontalPadding: root.theme.marginL
      verticalPadding: root.theme.marginS
      readonly property bool hasLocation: Number.isInteger(root.diagnostic?.line) && root.diagnostic.line > 0
      visible: !root.activeConflict && !!root.document && !!root.diagnostic
      enabled: hasLocation && !!root.diagnostic?.relativeFile
        && (root.diagnostic.relativeFile !== root.document?.file || codeEditor.visible)
      hoverEnabled: enabled
      Accessible.role: enabled ? Accessible.Button : Accessible.StaticText
      text: root.diagnostic ? root.tr(root.diagnostic.importer ? "editor.error-import" : hasLocation ? "editor.error-location" : "editor.error-file", {
        file: root.diagnostic.relativeFile, line: root.diagnostic.line, column: root.diagnostic.column ?? "-",
        message: root.diagnostic.message, importer: root.diagnostic.importer?.relativeFile,
        importLine: root.diagnostic.importer?.line, importColumn: root.diagnostic.importer?.column ?? "-"}) : ""
      onClicked: root.activateDiagnostic()

      HoverHandler {
        enabled: diagnosticStrip.enabled
        cursorShape: Qt.PointingHandCursor
      }

      contentItem: Text {
        text: diagnosticStrip.text
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
        color: root.theme.mError
        font.pixelSize: root.theme.fontSizeS
      }

      background: Rectangle {
        objectName: "playgroundDiagnosticBackground"
        color: diagnosticStrip.hovered || diagnosticStrip.down ? root.theme.mHover
          : Qt.tint(root.theme.mSurface, Qt.alpha(root.theme.mError, 0.08))
        border.color: root.theme.mPrimary
        border.width: diagnosticStrip.visible && diagnosticStrip.visualFocus ? root.theme.borderS : 0
      }
    }

    Rectangle {
      visible: documentFooter.visible || !!root.activeConflict
      Layout.fillWidth: true
      Layout.preferredHeight: root.theme.borderS
      color: root.theme.mOutline
    }

    RowLayout {
      id: documentFooter
      objectName: "playgroundDraftFooter"
      visible: !root.activeConflict && !!root.document && (!!root.draftStatus || root.document.fileItem)
      Layout.fillWidth: true
      Layout.preferredHeight: 60 * root.uiScale - root.theme.borderS
      Layout.leftMargin: root.theme.marginXL
      Layout.rightMargin: root.theme.marginXL
      spacing: root.theme.marginM

      RowLayout {
        id: status
        Layout.fillWidth: true
        spacing: root.theme.margin2S
        readonly property bool showingDraft: !root.applyError && root.draftStatus === "editor.draft-live"

        Text {
          objectName: "playgroundDraftStatus"
          Layout.fillWidth: !status.showingDraft
          Layout.minimumWidth: 0
          text: documentFooter.visible ? root.applyError || (root.draftStatus
            ? root.tr(status.showingDraft ? "editor.draft-not-applied" : root.draftStatus) : "") : ""
          textFormat: Text.PlainText
          elide: Text.ElideRight
          color: root.theme.mStandout
          font.pixelSize: 13 * root.uiScale
          font.weight: root.theme.fontWeightMedium
        }

        Text {
          objectName: "playgroundDraftDetail"
          Layout.fillWidth: true
          visible: status.showingDraft
          text: root.tr("editor.draft-live")
          elide: Text.ElideRight
          color: root.theme.mOnSurfaceVariant
          font.pixelSize: 13 * root.uiScale
        }
      }

      EditorAction {
        objectName: "playgroundApply"
        theme: root.theme
        emphasized: true
        text: root.tr("editor.apply")
        enabled: root.canApply
        onClicked: root.applyRequested()
      }
    }

    ColumnLayout {
      id: conflictFooter
      Layout.fillWidth: true
      visible: !!root.activeConflict
    }
  }

  FilesPopup {
    parent: toolsBand
    x: toolsBand.filesEnd - width
    y: toolsBand.height
    paneWidthLimit: toolsBand.filesEnd
    paneHeightLimit: body.height
    theme: root.theme
    tr: root.tr
    list: root.fileList
    onDismissed: keyboard => root.dismissFiles(keyboard)
    onReadRequested: file => root.fileRequested(file)
    onNewRequested: file => root.newFileRequested(file)
    onDeleteRequested: file => root.deleteFileRequested(file)
  }
  Component {
    id: conflictEditor
    ConflictEditor {
      id: editor
      anchors.fill: parent
      visible: root.activeConflict === editor
      tabSeat: sourceTabs
      footerSeat: conflictFooter
      theme: root.theme
      tr: root.tr
      status: root.libraryStatus(session.key)
      actions: root.conflictActions
      detachedFeedback: root.detachedFeedback
      onDismissed: root.dismissConflict(editor)
    }
  }
}
