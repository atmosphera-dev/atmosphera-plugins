pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import Quickshell
import "Documents.js" as Documents
import "Drafts.js" as Drafts
import "WindowTitle.js" as WindowTitle
import "WorkspaceState.js" as WorkspaceState
import "../EditorFiles.js" as EditorFiles
import "../FileItems.js" as FileItems
import "../FileRequests.js" as FileRequests
import "../Preview.js" as Preview

FloatingWindow {
  id: root

  required property var theme
  required property string colourScheme
  required property var chooseColourScheme
  required property var manifest
  required property var tr
  required property var installedPlugins
  property var knownFiles: []
  property var versionedFiles: []
  property var requestOpenFile: null
  required property bool workspaceReady
  required property var workspaceKeys
  required property var workspacePositions
  required property var editorShare
  required property var setWorkspaceKeys
  property var clearWorkspace: () => setWorkspaceKeys([])
  required property var rememberPosition
  required property var rememberEditorShare
  required property var previewEntries
  required property var stagePreview
  required property var previewCurrent
  required property var previewInputs
  required property var barPlacement
  required property var documentRevision
  required property var readFile
  property var readFileNeighbour: () => Promise.resolve({ok: false})
  required property var inspectionData
  required property var recoverDraft
  required property var recordDraft
  required property var applyDraft
  property var checkOpenFiles: () => {}
  property var fileWriteBlock: () => ""
  property var fileNotice: () => ({text: "", missing: false, error: false})
  required property var openEditorFiles
  required property var newFile
  required property var deleteAddedFile
  required property var libraryCatalog
  required property var libraryStatus
  required property var libraryActions
  required property var conflictActions
  required property var detachedFeedback
  property var workspacePlugins: []
  property var liveEditorShare: null
  property var fileList: null
  property alias pickerWindow: picker
  readonly property alias previewOwner: workspace
  property var documents: Documents.empty()
  property var draftStates: new Map()
  readonly property var draftReads: new Map()
  readonly property int openedIndex: Documents.activeIndex(documents)
  readonly property var openedFile: documents.tabs[openedIndex] ?? null
  readonly property var openedDraft: draftState(openedFile?.key)
  readonly property var openedDiagnosticsFeedback: openedFile?.readOnly && openedFile.kind !== "neighbour"
    ? null : openedDraft.feedback
  readonly property var openedFileNotice: fileNotice(openedFile?.key)
  property var neighbourOffer: null
  // Counts closes and resets, so work started before one can tell.
  property int presentation: 0
  readonly property string openedFileBlock: fileWriteBlock(openedFile?.key)
  readonly property real scale: theme.uiScaleRatio
  // 24 px at scale 1; the island theme exposes XL and S, not XXL.
  readonly property real workspaceInset: theme.marginXL + theme.marginS
  readonly property string previewOutput: root.screen?.name ?? ""

  title: tr("editor.title")
  visible: false
  maximized: true
  implicitWidth: 1440 * scale
  implicitHeight: 900 * scale
  minimumSize: Qt.size(720 * scale, 480 * scale)
  color: theme.mSurface
  Component.onCompleted: syncWorkspacePlugins()
  onWorkspaceReadyChanged: if (workspaceReady) syncWorkspacePlugins()
  onWorkspaceKeysChanged: if (workspaceReady) syncWorkspacePlugins()
  onPreviewOutputChanged: refreshActivePreviewInputs()
  onVisibleChanged: {
    if (!visible) {
      ++presentation;
      picker.closePicker();
      closeFiles();
      editorPane.closeConflictViews();
      editorPane.resetDrawer();
      draftReads.clear();
      workspace.clear();
      documents = Documents.empty();
    } else {
      for (const plugin of workspacePlugins)
        refreshDraft(plugin.pluginId);
    }
  }

  Connections {
    target: root.contentItem.Window.window
    function onActiveChanged() {
      if (root.contentItem.Window.window?.active) {
        root.checkOpenFiles();
        root.refreshNeighbours();
      }
      root.refreshActivePreviewInputs();
    }
  }

  function refreshActivePreviewInputs() {
    if (contentItem.Window.window?.active)
      refreshPreviewInputs(undefined, true);
  }

  function refreshPreviewInputs(onlyKey, pluginsOnly = false) {
    if (!visible)
      return;
    for (const plugin of workspacePlugins) {
      const key = plugin.pluginId;
      const state = draftState(key);
      // The already queued document operation will request fresh inputs.
      if ((!onlyKey || onlyKey === key) && (!pluginsOnly || plugin.kind !== "file")
          && !draftReads.has(key) && !state.applying && !state.writes.size)
        workspace.schedule(plugin);
    }
  }

  function toggle() {
    visible = !visible;
    if (visible)
      contentItem.Window.window?.requestActivate();
  }

  function present() {
    visible = true;
    contentItem.Window.window?.requestActivate();
  }

  function finishEditorResize() {
    if (liveEditorShare !== null)
      rememberEditorShare(liveEditorShare);
    liveEditorShare = null;
  }

  function openLibrary() {
    visible = true;
    editorPane.openLibrary();
    contentItem.Window.window?.requestActivate();
  }

  function addPlugin(plugin) {
    return setWorkspaceKeys(workspaceKeys.concat([plugin.pluginId]));
  }

  function addFile(item) {
    const requestedIn = presentation;
    return requestOpenFile(item).then(result => {
      const file = visible ? FileRequests.fileToShow(result, requestedIn, presentation) : null;
      if (file) {
        syncWorkspacePlugins();
        closeFiles();
        openFile(file.key, file.name);
      }
      return result;
    });
  }

  function discardWorkspaceViews(pluginId) {
    if (fileList?.request.owner.pluginId === pluginId)
      closeFiles();
    workspace.remove(pluginId);
    if (editorPane.details?.target.key === pluginId)
      editorPane.resetDrawer();
    draftReads.delete(pluginId);
    documents = Documents.removePlugin(documents, pluginId);
  }

  function syncWorkspacePlugins() {
    if (!workspaceReady)
      return;
    const previous = new Map(workspacePlugins.map(row => [row.pluginId, row]));
    const installed = new Map(installedPlugins().map(row => [row.pluginId, row]));
    for (const item of knownFiles)
      installed.set(item.key, Object.assign({pluginId: item.key}, item));
    const next = workspaceKeys.map(key => previous.get(key) || installed.get(key)).filter(Boolean);
    const keys = new Set(next.map(row => row.pluginId));
    for (const key of previous.keys())
      if (!keys.has(key))
        discardWorkspaceViews(key);
    workspacePlugins = next;
    for (const row of next)
      if (!previous.has(row.pluginId))
        refreshDraft(row.pluginId);
  }

  function removePlugin(pluginId) {
    setWorkspaceKeys(workspaceKeys.filter(key => key !== pluginId));
  }

  function resetWorkspace() {
    ++presentation;
    closeFiles();
    editorPane.resetDrawer();
    draftReads.clear();
    workspace.clear();
    documents = Documents.empty();
    clearWorkspace();
  }

  function workspacePlugin(key) {
    return workspacePlugins.find(row => row.pluginId === key);
  }

  function historyChanged(key) {
    root.refreshDocuments();
    root.refreshDraft(key);
    editorPane.refreshLibrary(key);
  }

  function libraryCleared(key) {
    draftReads.delete(key);
    setDraftState(key, Drafts.empty());
    documents = Documents.removePlugin(documents, key);
    if (fileList?.request.owner.pluginId === key)
      closeFiles();
    refreshDraft(key);
  }

  function draftState(key) {
    return draftStates.get(key) ?? Drafts.empty();
  }

  function setDraftState(key, state) {
    draftStates = new Map(draftStates).set(key, state);
  }

  function refreshDraft(key) {
    const owner = workspacePlugin(key);
    const state = draftState(key);
    if (!visible || !owner || state.applying || state.writes.size)
      return;
    const request = {owner};
    draftReads.set(key, request);
    workspace.invalidate(key);
    setDraftState(key, Object.assign({}, state, {feedback: null}));
    recoverDraft(key).then(result => root.finishDraftRead(request, result));
  }

  function finishDraftRead(request, result) {
    const key = request.owner.pluginId;
    if (!visible || workspacePlugin(key) !== request.owner || draftReads.get(key) !== request)
      return;
    draftReads.delete(key);
    if (!result.ok)
      return;
    setDraftState(key, Drafts.withJournal(draftState(key), result.value));
    workspace.schedule(request.owner);
  }

  function editDocument(request, text) {
    const next = Documents.edit(documents, request, text);
    if (next === documents)
      return;
    const document = next.tabs[Documents.activeIndex(next)];
    documents = next;
    const key = document.key;
    const edit = Drafts.startWrite(draftState(key), document.file, text);
    draftReads.delete(key);
    workspace.invalidate(key);
    setDraftState(key, edit.state);
    // Queue while handling the text event, before any close/removal can
    // release the view. Only construction of previews is debounced.
    const owner = workspacePlugin(key);
    recordDraft(key, document.file, text, document.fileBase)
      .then(result => root.finishDraftWrite(key, edit.write, result, owner, request));
  }

  function finishDraftWrite(key, write, result, owner, request) {
    const state = draftState(key);
    const next = Drafts.finishWrite(state, write, result);
    if (next === state)
      return;
    setDraftState(key, next);
    refreshDraft(key);
    if (owner?.kind === "file" && result.ok)
      draftReconciled(key, [write.file]);
    openDraftConflict(owner, request, result.value?.resolveTip);
  }

  function previewFeedback(key, feedback) {
    setDraftState(key, Drafts.withFeedback(draftState(key), feedback));
  }

  function applyOpenDraft() {
    if (openedFile?.readOnly || openedFileBlock || openedFileNotice.error)
      return;
    const key = openedFile?.key;
    const state = draftState(key);
    const next = Drafts.startApply(state, openedFileNotice.missing);
    if (next === state)
      return;
    setDraftState(key, next);
    const draft = next.applying;
    const owner = workspacePlugin(key), request = openedFile?.request;
    applyDraft(key, draft.id, draft.generation).then(result => root.finishDraftApply(key, draft, result, owner, request));
  }

  function finishDraftApply(key, draft, result, owner, request) {
    const state = draftState(key);
    const next = Drafts.finishApply(state, draft, result);
    if (next === state)
      return;
    setDraftState(key, next);
    refreshDraft(key);
    openDraftConflict(owner, request, result.draftConflict);
  }

  function openDraftConflict(owner, request, tip) {
    if (!tip || !visible || !owner || workspacePlugin(owner.pluginId) !== owner || !Documents.sameTabToken(openedFile?.request, request))
      return;
    const conflict = libraryStatus(owner.pluginId).conflict;
    if (conflict?.kind === "draft" && conflict.incomingTip === tip)
      editorPane.openConflict(owner.pluginId, owner.name);
  }

  function draftReconciled(key, files) {
    const writes = draftState(key).writes;
    refreshDocuments(tab => tab.key === key && files.includes(tab.file) && !writes.has(tab.file));
  }

  function openFile(key, file, kind = "source") {
    const plugin = workspacePlugin(key);
    if (!plugin)
      return;
    if (plugin.kind === "file" && (file !== plugin.name || kind !== "source")) {
      const existing = kind === "neighbour" && documents.tabs.some(tab => tab.key === key && tab.file === file && tab.kind === kind);
      if (!FileItems.neighbourPath(plugin, file) || (!existing && (kind !== "source" || !workspace.reachedNeighbour(key, file))))
        return;
      kind = "neighbour";
    }
    const next = Documents.select(documents, key, file, plugin.name, documentRevision(key), kind, plugin.kind === "file");
    documents = next.state;
    editorPane.showDocument();
    if (next.read) {
      if (kind === "shell") {
        const text = workspace.shellSource(file);
        documents = Documents.settle(documents, next.read, {ok: typeof text === "string", value: text});
      } else if (kind === "reference") {
        readFile(key, file).then(result => { root.documents = Documents.settle(root.documents, next.read, result); });
      } else if (kind === "neighbour") {
        loadNeighbour(key, file, next.read);
      } else {
        loadDocument(plugin, file, next.read);
      }
    }
  }

  function loadNeighbour(key, file, read) {
    readFileNeighbour(key, file).then(result => { root.documents = Documents.settle(root.documents, read, result); });
  }

  function refreshNeighbours() {
    const next = Documents.refresh(documents, documentRevision, () => true, "neighbour");
    documents = next.state;
    for (const tab of next.reads)
      loadNeighbour(tab.key, tab.file, tab.read);
  }

  function openNeighbourToEdit() {
    const tab = openedFile;
    FileItems.openNeighbourToEdit(workspacePlugin(tab?.key), tab, item => {
      root.neighbourOffer = null;
      return root.addFile(item);
    }, root.tr).then(text => {
      if (text && root.openedFile?.request === tab.request)
        root.neighbourOffer = {request: tab.request, text};
    });
  }

  function refreshDocuments(affected) {
    const next = Documents.refresh(documents, documentRevision, affected);
    documents = next.state;
    for (const tab of next.reads)
      loadDocument(workspacePlugin(tab.key), tab.file, tab.read);
  }

  function loadDocument(owner, file, read) {
    readFile(owner.pluginId, file).then(result => root.finishRead(owner, file, read, result));
  }

  function finishRead(owner, file, read, result) {
    if (workspacePlugin(owner.pluginId) !== owner)
      return;
    const memory = draftState(owner.pluginId).writes.get(file);
    const tab = documents.tabs.find(candidate => candidate.read === read);
    documents = Documents.settle(documents, read, memory ? {ok: true, value: memory.text, fileBase: tab?.fileBase} : result);
  }

  function showFiles() {
    if (fileList) {
      closeFiles();
      return;
    }
    if (openedFile?.fileItem)
      return;
    const owner = EditorFiles.chooseOwner(workspacePlugins.filter(row => row.kind !== "file"), openedFile);
    if (owner)
      loadFiles(owner, []);
  }

  function loadFiles(owner, rows) {
    const request = {owner};
    fileList = {request, rows, busy: true, error: ""};
    openEditorFiles(owner.pluginId).then(result => finishFiles(request, result));
  }

  function finishFiles(request, result) {
    if (EditorFiles.accepts(workspacePlugins, fileList?.request, request))
      fileList = {request, rows: result.ok ? result.value : [], busy: false, error: result.ok ? "" : "editor.files-unavailable"};
  }

  function closeFiles() {
    fileList = null;
  }

  function openListedFile(file) {
    if (!fileList || fileList.busy)
      return;
    const key = fileList.request.owner.pluginId;
    closeFiles();
    openFile(key, file);
  }

  function changeFiles(file, removing) {
    const list = fileList;
    if (!list || list.busy || (removing && !list.rows.some(row => row.path === file && row.canDelete)))
      return;
    const key = list.request.owner.pluginId;
    const write = draftState(key).writes.get(file);
    fileList = Object.assign({}, list, {busy: true, error: ""});
    const operation = removing ? deleteAddedFile(key, file) : newFile(key, file);
    operation.then(result => finishFileChange(list, file, removing, write, result));
  }

  function finishFileChange(list, file, removing, write, result) {
    const request = list.request;
    const key = request.owner.pluginId;
    if (result.ok && removing) {
      setDraftState(key, Drafts.forgetWrite(draftState(key), file, write));
      refreshDraft(key);
      if (EditorFiles.owns(workspacePlugins, request))
        documents = Documents.removeFile(documents, key, file);
    }
    if (!EditorFiles.accepts(workspacePlugins, fileList?.request, request))
      return;
    if (!result.ok) {
      fileList = Object.assign({}, list, {busy: false, error: removing ? "editor.file-delete-failed" : "editor.file-create-failed"});
      return;
    }
    if (!removing)
      openFile(key, file);
    loadFiles(request.owner, list.rows);
  }

  AddPluginWindow {
    id: picker
    parentWindow: root
    theme: root.theme
    tr: root.tr
    knownFiles: root.versionedFiles
    requestOpenFile: root.requestOpenFile ? root.addFile : null
    onPluginAdded: plugin => root.addPlugin(plugin)
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: 0

    RowLayout {
      objectName: "playgroundTitleBand"
      Layout.fillWidth: true
      Layout.preferredHeight: 55 * root.scale
      Layout.leftMargin: root.workspaceInset
      Layout.rightMargin: root.theme.marginL
      spacing: root.theme.marginL

      RowLayout {
        spacing: root.theme.marginS

        Text {
          objectName: "playgroundTitle"
          text: root.title
          color: root.theme.mOnSurface
          font.pixelSize: 16 * root.scale
          font.weight: root.theme.fontWeightSemiBold
        }

        Text {
          objectName: "playgroundVersion"
          text: WindowTitle.versionLabel(root.manifest)
          visible: text.length > 0
          color: root.theme.mOnSurfaceVariant
          font.pixelSize: root.theme.fontSizeS
          Accessible.role: Accessible.StaticText
          Accessible.name: root.tr("editor.version", {version: root.manifest?.version ?? ""})
        }
      }

      Flickable {
        id: pills
        Layout.fillWidth: true
        Layout.preferredHeight: pillRow.implicitHeight
        contentWidth: pillRow.width
        contentHeight: pillRow.height
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.HorizontalFlick
        clip: true

        RowLayout {
          id: pillRow
          spacing: root.theme.marginS

          Repeater {
            model: root.workspacePlugins
            delegate: PluginPill {
              required property var modelData
              theme: root.theme
              label: FileItems.pillLabel(modelData, root.workspacePlugins)
              leadingIcon: modelData.kind === "file" ? "file" : ""
              pathTooltip: modelData.kind === "file" ? modelData.path : ""
              current: (editorPane.conflictKey || root.openedFile?.key) === modelData.pluginId
              waitingUpdate: !!root.libraryStatus(modelData.pluginId).conflict
              removeLabel: root.tr("editor.remove", {plugin: label})
              waitingLabel: root.tr("library.waiting-detail")
              onRemoved: root.removePlugin(modelData.pluginId)
            }
          }

          WindowIconButton {
            objectName: "playgroundAdd"
            theme: root.theme
            iconName: "plus"
            label: root.tr("editor.picker")
            rounded: true
            enabled: root.workspaceReady
            onClicked: picker.open(root.installedPlugins(), root.workspacePlugins)
          }
        }
      }

      Basic.Button {
        id: reset
        objectName: "playgroundReset"
        text: root.tr("editor.reset")
        implicitHeight: 32 * root.scale
        padding: 0
        leftPadding: root.theme.marginL
        rightPadding: root.theme.marginL
        hoverEnabled: true
        enabled: root.workspacePlugins.length > 0 || Object.keys(root.workspacePositions).length > 0
        onClicked: root.resetWorkspace()
        readonly property color foreground: hovered || down ? root.theme.mOnHover : root.theme.mOnSurfaceVariant

        background: Rectangle {
          radius: root.theme.radiusXS
          color: reset.down || reset.hovered ? root.theme.mHover : "transparent"
          border.color: reset.visualFocus ? root.theme.mPrimary : root.theme.mOutline
          border.width: root.theme.borderS
        }

        contentItem: Text {
          text: reset.text
          color: reset.foreground
          opacity: reset.enabled ? 1 : 0.6
          font.pixelSize: 13 * root.scale
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
        }
      }

      WindowIconButton {
        objectName: "playgroundFullscreen"
        theme: root.theme
        iconName: root.fullscreen ? "minimize" : "maximize"
        label: root.tr(root.fullscreen ? "editor.normal" : "editor.fullscreen")
        onClicked: root.fullscreen = !root.fullscreen
      }

      WindowIconButton {
        objectName: "playgroundMaximize"
        theme: root.theme
        visible: !root.fullscreen
        iconName: root.maximized ? "copy" : "square"
        label: root.tr(root.maximized ? "editor.restore" : "editor.maximize")
        onClicked: root.maximized = !root.maximized
      }

      WindowIconButton {
        objectName: "playgroundClose"
        theme: root.theme
        iconName: "x"
        label: root.tr("editor.close")
        onClicked: root.visible = false
      }
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: root.theme.borderS
      color: root.theme.mOutline
    }

    RowLayout {
      id: panes
      Layout.fillWidth: true
      Layout.fillHeight: true
      spacing: 0
      // Only the line's slot consumes space; the input overlaps both panes.
      readonly property real paneWidth: Math.max(0, width - divider.implicitWidth)
      readonly property real editorWidth: WorkspaceState.editorWidth(paneWidth, root.liveEditorShare ?? root.editorShare, root.scale)

      Workspace {
        id: workspace
        theme: root.theme
        inset: root.workspaceInset
        tr: root.tr
        previewEntries: root.previewEntries
        stagePreview: root.stagePreview
        previewCurrent: root.previewCurrent
        previewInputs: root.previewInputs
        outputName: root.previewOutput
        barPlacement: root.barPlacement
        inspectionData: root.inspectionData
        openedFile: root.openedFile
        highlightLocation: editorPane.highlightLocation
        selection: root.workspaceKeys
        savedPositions: root.workspacePositions
        onPositionCommitted: (id, position, area) => root.rememberPosition(id, position, area)
        onFileRequested: (key, file) => root.openFile(key, file)
        onFeedbackReady: (key, feedback) => root.previewFeedback(key, feedback)
        Layout.fillWidth: true
        Layout.fillHeight: true
      }

      PaneDivider {
        id: divider
        enabled: root.workspaceReady
        Layout.fillHeight: true
        z: 1
        theme: root.theme
        movementPlane: panes
        span: panes.paneWidth
        share: span > 0 ? panes.editorWidth / span : 0
        minimumX: span - WorkspaceState.editorWidth(span, 1, root.scale)
        maximumX: span - WorkspaceState.editorWidth(span, 0, root.scale)
        onMoved: x => { if (span > 0) root.liveEditorShare = (span - x) / span; }
        onReleased: root.finishEditorResize()
        onCanceled: root.liveEditorShare = null
        onResetRequested: root.rememberEditorShare(null)
      }

      EditorPane {
        id: editorPane
        theme: root.theme
        colourScheme: root.colourScheme
        onColourSchemeRequested: scheme => root.chooseColourScheme(scheme)
        tr: root.tr
        hasWorkspacePlugins: root.workspacePlugins.some(row => row.kind !== "file")
        libraryCatalog: root.libraryCatalog
        libraryStatus: root.libraryStatus
        libraryActions: root.libraryActions
        conflictActions: root.conflictActions
        detachedFeedback: root.detachedFeedback
        documentState: root.documents
        fileList: root.fileList
        isDirty: tab => !tab.readOnly && Drafts.dirty(root.draftState(tab.key), tab.file)
        draftStatus: root.openedFile?.readOnly ? "" : Drafts.status(root.openedDraft)
        canApply: !root.openedFile?.readOnly && !root.openedFileBlock && !root.openedFileNotice.error
          && Drafts.canApply(root.openedDraft, root.openedFileNotice.missing)
        applyError: root.openedFile?.fileItem ? root.openedFileBlock || root.openedDraft.applyError : ""
        fileNotice: (root.neighbourOffer?.request === root.openedFile?.request ? root.neighbourOffer?.text : "")
          || root.openedFileNotice.text
        onOpenNeighbourRequested: root.openNeighbourToEdit()
        fileRefusal: root.openedDraft.feedback?.fileRefusal ?? ""
        fileUsesApi: root.openedDraft.feedback?.fileUsesApi ?? false
        pluginApiLines: {
          const revision = workspace.inspectionRevision;
          return workspace.fileApiMarks(root.openedFile);
        }
        diagnostics: root.openedDiagnosticsFeedback?.errors ?? []
        diagnosticIdentity: Preview.diagnosticIdentity(root.openedFile?.key, root.openedDiagnosticsFeedback)
        reachedDiagnosticNeighbour: {
          const revision = workspace.inspectionRevision;
          const tab = root.openedFile;
          return tab?.fileItem && tab.kind === "source" ? file => workspace.reachedNeighbour(tab.key, file) : null;
        }
        partValues: (key, location, target) => workspace.partValues(key, location, target)
        inspectionRevision: workspace.inspectionRevision
        onTabRequested: (key, file, kind) => root.openFile(key, file, kind)
        onTabClosed: request => root.documents = Documents.close(root.documents, request)
        onTextEdited: (request, text) => root.editDocument(request, text)
        onApplyRequested: root.applyOpenDraft()
        onFilesRequested: root.showFiles()
        onFilesDismissed: root.closeFiles()
        onFileRequested: file => root.openListedFile(file)
        onNewFileRequested: file => root.changeFiles(file, false)
        onDeleteFileRequested: file => root.changeFiles(file, true)
        Layout.fillHeight: true
        Layout.preferredWidth: panes.editorWidth
      }
    }
  }
}
