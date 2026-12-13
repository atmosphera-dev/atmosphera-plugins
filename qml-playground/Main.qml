pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Services.Plugins
import "editor"
import "editor/Highlight.js" as Highlight

Item {
  id: root

  required property var pluginApi
  readonly property alias backend: engine
  readonly property PlaygroundWindow editorWindow: editor.item as PlaygroundWindow
  property int catalogRevision: 0
  property var librarySource: null
  readonly property string colourScheme: Highlight.schemeName(pluginApi.pluginSettings?.codeColourScheme)

  function chooseColourScheme(scheme: string): void {
    if (root.pluginApi.settingsReady && scheme !== root.colourScheme) {
      root.pluginApi.pluginSettings.codeColourScheme = scheme;
      root.pluginApi.saveSettings();
    }
  }

  Backend {
    id: engine
    pluginApi: root.pluginApi
  }

  LazyLoader {
    id: editor
    component: PlaygroundWindow {
      // Let the window's visibility handler clean up before unloading it.
      onClosed: Qt.callLater(root.discardClosedWindow)
      theme: root.pluginApi.theme
      colourScheme: root.colourScheme
      chooseColourScheme: root.chooseColourScheme
      manifest: root.pluginApi.manifest
      tr: (key, args) => {
        const revision = root.pluginApi.translationVersion;
        return root.pluginApi.tr(key, args || {});
      }
      installedPlugins: () => engine.editorPlugins()
      knownFiles: engine.knownFiles
      versionedFiles: engine.versionedFiles
      requestOpenFile: item => engine.openFileItem(item)
      workspaceReady: engine.ready
      workspaceKeys: engine.workspaceKeys
      workspacePositions: engine.workspacePositions
      editorShare: engine.editorShare
      setWorkspaceKeys: keys => engine.setWorkspaceKeys(keys)
      clearWorkspace: () => engine.resetWorkspace()
      rememberPosition: (id, point, area) => engine.rememberWorkspacePosition(id, point, area)
      rememberEditorShare: share => engine.rememberEditorShare(share)
      previewEntries: key => engine.previewEntries(key)
      stagePreview: key => engine.stageIslandPreview(key)
      previewCurrent: (key, staged) => engine.previewCurrent(key, staged)
      previewInputs: (key, output, roles) => engine.previewInputs(key, output, roles)
      barPlacement: previewOutput ? root.pluginApi.barPlacementFor(previewOutput) : null
      inspectionData: () => engine.inspectionData()
      documentRevision: key => engine.appliedDirectory(key)
      readFile: (key, file) => engine.readFile(key, file)
      readFileNeighbour: (key, file) => engine.readFileNeighbour(key, file)
      recoverDraft: key => engine.recoverDraft(key)
      recordDraft: (key, file, text, observed) => engine.recordDraft(key, file, text, observed)
      applyDraft: (key, id, generation) => engine.applyDraft(key, id, generation)
      checkOpenFiles: () => engine.checkOpenFiles()
      fileWriteBlock: key => engine.fileWriteBlock(key)
      fileNotice: key => engine.fileNotice(key)
      openEditorFiles: key => engine.openEditorFiles(key)
      newFile: (key, file) => engine.newFile(key, file)
      deleteAddedFile: (key, file) => engine.deleteAddedFile(key, file)
      libraryCatalog: {
        const revision = root.catalogRevision;
        return {revision, ready: engine.ready, supported: engine.supported, error: engine.startupError,
          rows: engine.ready ? engine.forkablePlugins() : [], files: engine.versionedFiles};
      }
      libraryStatus: key => engine.libraryStatus(key)
      conflictActions: ({
          inspect: (key, tip, file) => engine.conflictFile(key, file, tip),
          saveChoices: (key, tip, file, choices) => engine.saveFileConflictChoices(key, tip, file, choices),
          resolve: (key, tip, file, text, notify) => engine.resolveFile(key, file, text, notify, tip),
          finish: (key, tip, notify) => engine.completeMerge(key, notify, tip),
          cancel: (key, tip, notify) => engine.abortMerge(key, notify, tip),
          resume: (key, tip, notify) => engine.resumeMerge(key, notify, tip)
        })
      libraryActions: ({
          history: (key, notify) => engine.history(key, notify),
          fork: (key, notify) => engine.fork(key, notify),
          retry: (key, notify) => engine.retryUpdate(key, notify),
          rename: (key, commit, name, notify) => engine.setVersionName(key, commit, name, notify),
          restore: (key, commit, notify) => engine.restoreLibraryVersion(key, commit, notify),
          clear: (key, notify) => engine.clearLibraryVersions(key, notify).then(result => {
            if (result.ok && !engine.knownFiles.some(item => item.key === key))
              root.editorWindow?.libraryCleared(key);
            return result;
          })
        })
      detachedFeedback: request => root.pluginApi.showToast?.(request)
    }
  }

  Connections {
    target: engine
    function onDraftChanged(pluginId) { root.editorWindow?.refreshDraft(pluginId); }
    function onHistoryChanged(pluginId) { root.editorWindow?.historyChanged(pluginId); }
    function onDraftReconciled(pluginId, files) { root.editorWindow?.draftReconciled(pluginId, files); }
    function onFilePreviewChanged(key) { root.editorWindow?.refreshPreviewInputs(key); }
  }

  Connections {
    target: root.pluginApi
    function onCurrentLanguageChanged() { root.editorWindow?.refreshPreviewInputs(); }
  }

  Repeater {
    model: root.editorWindow ? engine.workspaceKeys : []
    Item {
      id: translationWatch
      required property string modelData
      readonly property var targetApi: Service.getPluginAPI(modelData)
      onTargetApiChanged: root.editorWindow?.refreshPreviewInputs(modelData)
      Connections {
        target: translationWatch.targetApi
        function onTranslationVersionChanged() { root.editorWindow?.refreshPreviewInputs(translationWatch.modelData); }
      }
    }
  }

  Connections {
    target: Registry
    function onPluginsChanged() {
      ++root.catalogRevision;
      engine.setWorkspaceKeys(engine.workspaceKeys);
      root.editorWindow?.refreshDocuments();
    }
  }

  function discardClosedWindow() {
    editor.active = false;
  }

  function toggleEditor() {
    editor.active = true;
    editorWindow?.toggle();
  }

  function openLibraryFromPanel(source) {
    const screen = source.panelOpenScreen;
    if (!screen || !source.closePanel(screen))
      return;
    librarySource = source;
    Qt.callLater(root.finishLibraryHandoff);
  }

  // The source keeps keyboard ownership through its close animation. Release
  // that host before the editor claims focus or remounts its workspace.
  function finishLibraryHandoff() {
    if (!librarySource || librarySource.panelOpenScreen)
      return;
    librarySource = null;
    editor.active = true;
    editorWindow?.openLibrary();
  }

  Connections {
    target: root.librarySource
    function onPanelOpenScreenChanged() { Qt.callLater(root.finishLibraryHandoff); }
  }

  IpcHandler {
    target: "plugin:qml-playground"
    function toggle(): void { root.toggleEditor(); }
  }
}
