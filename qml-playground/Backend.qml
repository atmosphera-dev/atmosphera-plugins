import QtQuick
import Quickshell
import Quickshell.Io
import qs.Services.Plugins
import "Repository.js" as Repository
import "Preview.js" as Preview
import "PreviewInputs.js" as PreviewInputs
import "EditorFiles.js" as EditorFiles
import "DraftWriteQueue.js" as DraftWriteQueue
import "FileItems.js" as FileItems
import "FileDrafts.js" as FileDrafts
import "editor/LibraryFeedback.js" as LibraryFeedback
import "editor/WorkspaceState.js" as WorkspaceState

Item {
  id: root

  required property var pluginApi
  readonly property bool supported: {
    // QML method arity does not expose optional completion parameters. The
    // owner-aware selection accessor arrived with completion receipts.
    return !!pluginApi?.dataDir && typeof Registry["workingCopySelection"] === "function"
      && typeof Service["setPluginWorkingCopy"] === "function"
      && typeof Service["clearPluginWorkingCopy"] === "function"
      && typeof Service["registerUpdateInterceptor"] === "function";
  }
  property bool ready: false
  property string startupError: ""
  property var busyPlugins: ({})
  property var _repository: null
  property var _selection: ({})
  property var _upstream: ({})
  property var _workspace: ({keys: [], positions: {}})
  // Counts resets, so an open requested before one cannot add its file after it.
  property int _workspaceGeneration: 0
  readonly property var workspaceKeys: _workspace.keys
  readonly property var workspacePositions: _workspace.positions
  readonly property var editorShare: _workspace.editorShare ?? null
  property var _knownFiles: []
  readonly property var knownFiles: _knownFiles.map(FileItems.fileItem).filter(Boolean)
  property var _fileHistory: new Set()
  readonly property var versionedFiles: FileItems.filesWithHistory(knownFiles, _fileHistory)
  readonly property var _fileQueue: new Map()
  readonly property var _fileDraftWrites: new Map()
  readonly property var _fileChecks: new Map()
  property var _diskStates: ({})
  property var _fileConflicts: ({})
  property var _alerts: ({})
  property var _draftAlerts: ({})
  property int _draftConflictSequence: 0
  property var _events: ({})
  property var _paused: ({})
  property var _cleanup: ({})
  property var _draftBuffers: new Map()
  property var _operationQueue: new Map()
  property int _previewSequence: 0
  property var _inspectionData: null
  readonly property var _previewRoles: Preview.roles
  property int _requestSequence: 0
  property bool _started: false
  property bool _registered: false
  property bool _replayComplete: false
  property bool _stopping: false

  signal historyChanged(string pluginId)
  signal draftChanged(string pluginId)
  signal draftReconciled(string pluginId, var files)
  signal filePreviewChanged(string key)

  Component {
    id: commandFactory
    Command {}
  }

  // Watch original code files copied into the preview, not the staged copies.
  // The directory watches catch entry replacement and recreation without polling.
  Repeater {
    id: fileWatches
    model: root.workspaceKeys.filter(key => key.startsWith("file:"))
    Item {
      id: fileWatch
      required property string modelData
      property var watchDirectories: []
      property var watchNeighbours: []
      function rearm(path, directories) {
        if (JSON.stringify(watchDirectories) !== JSON.stringify(directories))
          watchDirectories = directories;
        targetWatch.path = "";
        targetWatch.path = path;
      }
      function rearmNeighbours(neighbours) {
        if (JSON.stringify(watchNeighbours) !== JSON.stringify(neighbours))
          watchNeighbours = neighbours;
      }

      Repeater {
        model: fileWatch.watchDirectories.concat(fileWatch.watchNeighbours)
        Item {
          id: watched
          required property string modelData
          FileView {
            path: watched.modelData
            preload: false
            watchChanges: true
            onFileChanged: root._scheduleFileCheck(fileWatch.modelData, true)
          }
        }
      }
      FileView {
        id: targetWatch
        preload: false
        watchChanges: true
        onFileChanged: root._scheduleFileCheck(fileWatch.modelData)
      }
      Component.onCompleted: root._scheduleFileCheck(modelData)
    }
  }

  Connections {
    target: root.supported ? Service : null
    function onPluginsFullyLoadedChanged() { root._start(); }
    function onPluginLoaded(pluginId) {
      if (pluginId === root.pluginApi.pluginId)
        root._start();
    }
  }

  Component.onCompleted: Qt.callLater(root._start)
  Component.onDestruction: {
    _stopping = true;
    // The shell unregisters this owner and clears its copies when required.
    // A reload of the playground must leave the current copies serving.
  }

  function _tr(key, args) {
    return pluginApi.tr(key, args || {});
  }

  function _run(command, extra, input, allowed) {
    if (_stopping)
      return Promise.reject(new Error(_tr("errors.unavailable")));
    return new Promise((resolve, reject) => {
      const environment = Object.assign({
        PATH: Quickshell.env("PATH") || "/usr/bin:/bin",
        HOME: root.pluginApi.dataDir,
        TMPDIR: root.pluginApi.dataDir,
        LC_ALL: "C.UTF-8",
        GIT_CONFIG_GLOBAL: "/dev/null",
        GIT_CONFIG_NOSYSTEM: "1",
        GIT_ATTR_NOSYSTEM: "1",
        GIT_TERMINAL_PROMPT: "0",
        GIT_MERGE_AUTOEDIT: "no",
        PYTHONUTF8: "1"
      }, extra || {});
      const job = commandFactory.createObject(root, {
        command, environment, input: input === undefined ? null : input,
        finish: result => {
          if (result.code === 0 || (allowed || []).includes(result.code))
            resolve(result);
          else
            reject(new Error(result.error || result.text.trim() || command[0] + " exited with " + result.code));
        }
      });
      if (job)
        job.running = true;
      else
        reject(new Error(root._tr("errors.unavailable")));
    });
  }

  function _fs(args, input) {
    return _run(["python3", pluginApi.pluginDir + "/filesystem.py"].concat(args), null, input);
  }

  function _eligible(key) {
    const manifest = Registry.getPluginManifest(key);
    const source = Registry.getPluginSourceUrl(key);
    return !!Repository.slot(key) && !!manifest && manifest.id !== "qml-playground"
      && Registry.isPluginDownloaded(key) && !!source && source !== Registry.builtinSourceUrl;
  }

  function _start() {
    if (_started || !supported || !Service.pluginsFullyLoaded || !Service.isPluginLoaded(pluginApi.pluginId))
      return;
    _started = true;
    _registered = Service.registerUpdateInterceptor(pluginApi.pluginId, {
      claim: event => !!root._selection[event.pluginId]
        && !root.cleanupPending(event.pluginId)
        && root._serves(event.pluginId, root._selection[event.pluginId]),
      updated: event => root._enqueue(event, true),
      replayComplete: () => {
        root._replayComplete = true;
        // Snapshot at the boundary, not after the async Git work drains. A
        // later manifest read could see an activation still awaiting delivery.
        for (const key of Object.keys(root._selection))
          root._enqueueCatchUp(key);
      }
    });
    if (!_registered) {
      startupError = _tr("errors.unavailable");
      return;
    }
    const state = pluginApi.state || {};
    _knownFiles = Array.from(new Set((Array.isArray(state._knownFiles) ? state._knownFiles : []).filter(FileItems.fileItem)));
    _workspace = WorkspaceState.reconcile(state._workspace, _editorKeys(), _knownFiles);
    _upstream = Object.assign({}, state._upstream);
    const selection = {};
    for (const key of Object.keys(state)) {
      if (Repository.slot(key) && root._validRevision(key, state[key]))
        selection[key] = state[key];
    }
    _selection = selection;
    _repository = Repository.open(_run, _fs, pluginApi.dataDir);
    _repository.init().then(() => root._repository.sweepStagedRoots().catch(error => {
      console.warn("QML Playground startup sweep: " + error.message);
    })).then(() => Promise.all(Object.keys(selection).filter(_eligible).map(key =>
      root._operation(key, repo => root._restore(key, repo), true)))).then(() =>
        FileItems.loadHistoryKeys(root.knownFiles, key => root._repository.forFile(key).head())).then(keys => {
      root._fileHistory = keys;
      root._workspace = WorkspaceState.reconcile(root._workspace, root._editorKeys(), root._knownFiles);
      if (state._workspace && JSON.stringify(state._workspace) !== JSON.stringify(root._workspace))
        root._persist();
      root.checkOpenFiles(false);
      for (const item of root.knownFiles.filter(item => !root.workspaceKeys.includes(item.key)))
        root._queueFile(item, store => store.readConflict().then(receipt => root._setFileConflict(item, receipt)));
      root.ready = true;
      root._drainAll();
    }, error => {
      root.startupError = error.message;
      root._report("", error.message);
    });
  }

  function _validRevision(key, path) {
    const prefix = pluginApi.dataDir + "/rev/" + Repository.slot(key) + "/";
    return typeof path === "string" && path.startsWith(prefix)
      && /^[1-9]\d*-[0-9a-f]{12}$/.test(path.slice(prefix.length));
  }

  function _persist() {
    pluginApi.state = Object.assign({}, _selection, {_upstream, _workspace, _knownFiles});
    pluginApi.saveState();
  }

  function _editorKeys() {
    return editorPlugins().map(row => row.pluginId);
  }

  function setWorkspaceKeys(keys) {
    if (!ready)
      return false;
    const next = WorkspaceState.reconcile(Object.assign({}, _workspace, {keys}), _editorKeys(), _knownFiles);
    if (next.keys.length === workspaceKeys.length && next.keys.every((key, index) => key === workspaceKeys[index]))
      return false;
    _workspace = next;
    _persist();
    return true;
  }

  function rememberWorkspacePosition(id, point, workArea) {
    if (!ready)
      return;
    const next = WorkspaceState.prunePositions(WorkspaceState.positionsToState({[id]: point}, workArea), workspaceKeys, _knownFiles);
    if (!next[id])
      return;
    _workspace = Object.assign({}, _workspace, {positions: Object.assign({}, workspacePositions, next)});
    _persist();
  }

  function rememberEditorShare(share) {
    if (!ready || share === editorShare || (share !== null && !WorkspaceState.validEditorShare(share)))
      return;
    const next = Object.assign({}, _workspace);
    if (share === null)
      delete next.editorShare;
    else
      next.editorShare = share;
    _workspace = next;
    _persist();
  }

  function resetWorkspace() {
    if (!ready)
      return;
    ++_workspaceGeneration;
    _workspace = Object.assign({}, _workspace, {keys: [], positions: {}});
    _persist();
  }

  function _fileItem(key) {
    return knownFiles.find(item => item.key === key);
  }

  function _installedFiles() {
    return Registry.getAllInstalledPluginIds().map(pluginId => ({pluginId,
      name: Registry.getPluginManifest(pluginId)?.name || pluginId,
      directory: Registry.getInstalledPluginDir(pluginId)}));
  }

  function resolvedPlacement(path) {
    return FileItems.resolvedPlacement(root._fs, path, root._installedFiles());
  }

  function _externalPath(item) {
    return root.resolvedPlacement(item.path).then(placement => {
      if (placement.kind === "plugin") {
        const plugin = Registry.getPluginManifest(placement.key)?.name || placement.key;
        const message = root._tr("errors.file-points-into-plugin", {file: item.name, plugin});
        throw Object.assign(new Error(message), {libraryMessage: message});
      }
      return placement.realPath;
    });
  }

  function _fileWatcher(key) {
    for (let index = 0; index < fileWatches.count; ++index) {
      const watcher = fileWatches.itemAt(index);
      if (watcher?.modelData === key)
        return watcher;
    }
    return null;
  }

  function _rearmFile(item, path) {
    if (!workspaceKeys.includes(item.key))
      return Promise.resolve();
    return _fs(["user-file-watch-directories", item.folder, path]).then(result => {
      root._fileWatcher(item.key)?.rearm(path, JSON.parse(result.text));
    });
  }

  function checkOpenFiles(refreshNeighbours = true) {
    for (const key of workspaceKeys)
      _scheduleFileCheck(key, refreshNeighbours);
  }

  function _scheduleFileCheck(key, refreshNeighbours = false) {
    const item = _fileItem(key);
    if (!item || !_repository || _stopping || !workspaceKeys.includes(key))
      return;
    if (_fileChecks.has(key)) {
      if (refreshNeighbours)
        _fileChecks.set(key, true);
      return;
    }
    _fileChecks.set(key, refreshNeighbours);
    _queueFile(item, store => {
      const refresh = root._fileChecks.get(key);
      root._fileChecks.delete(key);
      if (root.workspaceKeys.includes(key))
        return root._captureFile(store, item, refresh);
    });
  }

  function _setDiskState(key, state) {
    const old = _diskStates[key];
    if (!old || Object.keys(state).some(name => old[name] !== state[name])) {
      _diskStates = Object.assign({}, _diskStates, {[key]: state});
      return true;
    }
    return false;
  }

  function _captureFile(store, item, refreshNeighbours = false) {
    const key = item.key;
    let resolved = false;
    return store.disk(path => {
      resolved = true;
      return root._rearmFile(item, path);
    }).then(snapshot =>
      store.recoverWrite(snapshot).then(written =>
        store.capture(snapshot, !written && root._diskStates[key]?.missing).then(change =>
        store.syncConflict(snapshot, change).then(receipt => store.accepted().then(accepted => {
          const previous = root._diskStates[key]?.accepted;
          const state = {clash: !!receipt, missing: change.kind === "missing", error: "",
            path: snapshot.path, hash: snapshot.hash, accepted: accepted?.hash};
          const changed = root._setDiskState(key, state);
          root._setFileConflict(item, receipt);
          const versionRefresh = FileDrafts.shouldRefreshCapture(previous, state.accepted, change, written);
          if (versionRefresh)
            root._finishFileVersionChange(key, {ok: true}, !!state.accepted && !state.accepted.startsWith("disk:"), true);
          else if (changed)
            root.historyChanged(key);
          if (FileDrafts.shouldRefreshNeighbours(refreshNeighbours, versionRefresh, state))
            root.filePreviewChanged(key);
          return {snapshot, change, written, receipt};
        }))))).catch(error => {
      const rearm = resolved ? Promise.resolve() : root._rearmFile(item, "").catch(() => {});
      return rearm.then(() => {
        root._fileCaptureFailed(key, error);
        throw error;
      });
    });
  }

  function _fileCaptureFailed(key, error) {
    if (_setDiskState(key, Object.assign({}, _diskStates[key], {error: error.message})))
      historyChanged(key);
  }

  function fileWriteBlock(key) {
    return _diskStates[key]?.clash ? _tr("editor.file-resolve-first") : "";
  }

  function fileNotice(key) {
    const state = _diskStates[key];
    const item = state && _fileItem(key);
    if (!item)
      return {text: "", missing: false, error: false};
    const home = Quickshell.env("HOME");
    const folder = home && (item.folder === home || item.folder.startsWith(home + "/"))
      ? "~" + item.folder.slice(home.length) : item.folder;
    const text = state.error ? _tr("editor.file-read-error", {file: item.name, reason: state.error})
      : state.missing ? _tr("editor.file-missing", {file: item.name, folder}) : "";
    return {text, missing: !!state.missing, error: !!state.error};
  }

  function _setFileConflict(item, receipt) {
    const status = FileDrafts.conflictStatus(receipt, item.name);
    if (JSON.stringify(_fileConflicts[item.key] ?? null) === JSON.stringify(status))
      return;
    _fileConflicts = Object.assign({}, _fileConflicts, {[item.key]: status});
    historyChanged(item.key);
  }

  function openFileItem(item) {
    if (!ready || !item)
      return Promise.resolve({ok: false});
    const requestedIn = _workspaceGeneration;
    return _queueFile(item, (store, repo) => root.resolvedPlacement(item.path).then(placement => {
      if (placement.kind === "plugin") {
        const name = Registry.getPluginManifest(placement.key)?.name || placement.key;
        return {offer: FileItems.pluginOffer({pluginId: placement.key, name}, root.editorPlugins())};
      }
      return store.accepted().then(snapshot => snapshot || store.disk().then(disk => {
        if (disk.content === null)
          throw new Error("Expected a regular file");
        return repo.create(() => disk.content);
      })).then(() => {
        if (!root._knownFiles.includes(item.path)) {
          root._knownFiles = root._knownFiles.concat(item.path);
          root._persist();
        }
        if (requestedIn === root._workspaceGeneration)
          root.setWorkspaceKeys(root.workspaceKeys.concat(item.key));
        return repo.head().then(head => {
          root._fileHistory = FileItems.setHistory(root._fileHistory, item.key, !!head);
          root.historyChanged(item.key);
          return root._captureFile(store, item).then(() => ({item}), () => ({item}));
        });
      });
    }));
  }

  function _operateFile(key, action) {
    const item = _fileItem(key);
    if (!item || !ready || _stopping)
      return Promise.resolve({ok: false, error: _tr("errors.unavailable")});
    return _queueFile(item, action);
  }

  function readFileNeighbour(key, file) {
    const owner = _fileItem(key);
    if (!FileItems.neighbourPath(owner, file))
      return Promise.resolve({ok: false});
    return _fs(["read-neighbour", owner.folder, file]).then(result => ({ok: true, value: JSON.parse(result.text)}),
      () => ({ok: false}));
  }

  function _queueFile(item, action) {
    const key = item.key;
    const previous = _fileQueue.get(key) ?? Promise.resolve();
    const result = previous.then(() => {
      const repo = root._repository.forFile(key);
      return action(FileDrafts.open(root._fs, root.pluginApi.dataDir, item, () => root._externalPath(item),
        repo, root._repository.mergeText), repo, item);
    })
      .then(value => ({ok: true, value}), error => ({ok: false, error: error.message, libraryMessage: error.libraryMessage}));
    _fileQueue.set(key, result);
    return result.then(receipt => {
      if (root._fileQueue.get(key) === result)
        root._fileQueue.delete(key);
      return receipt;
    });
  }

  function _queueFileDraft(item, content, observed) {
    const key = item.key;
    const waiting = _fileDraftWrites.get(key);
    if (waiting) {
      waiting.content = content;
      waiting.observed = observed;
      return waiting.result;
    }
    const write = {content, observed};
    write.result = _queueFile(item, store => {
      root._fileDraftWrites.delete(key);
      return store.write(write.content, write.observed).then(result => {
        const disk = root._diskStates[key];
        const synced = disk?.path ? store.syncConflict(disk, result) : Promise.resolve(null);
        return synced.then(receipt => {
          const touched = root._setDiskState(key, Object.assign({}, disk, {clash: !disk?.missing && !!receipt}));
          if (touched)
            root.historyChanged(key);
          root._setFileConflict(item, receipt);
          return result;
        });
      });
    });
    _fileDraftWrites.set(key, write);
    return write.result;
  }

  function _setSelection(key, path, meta) {
    if ((_selection[key] || "") !== path)
      _setDraftConflict(key, null);
    const next = Object.assign({}, _selection);
    if (path)
      next[key] = path;
    else
      delete next[key];
    _selection = next;
    if (meta !== undefined) {
      const metadata = Object.assign({}, _upstream);
      if (meta)
        metadata[key] = meta;
      else
        delete metadata[key];
      _upstream = metadata;
    }
    _persist();
  }

  function _meta(key, value) {
    const next = Object.assign({}, _upstream);
    if (value)
      next[key] = value;
    else
      delete next[key];
    _upstream = next;
    _persist();
  }

  function _backgroundFeedback(request) {
    if (!_stopping)
      pluginApi?.showToast?.(request);
  }

  function _report(key, message, notify = root._backgroundFeedback) {
    const description = key ? (Registry.getPluginManifest(key)?.name || key) + ": " + message : message;
    console.warn("QML Playground: " + description);
    notify({kind: "error", title: _tr("panel.title"), description});
  }

  function _backgroundUpdateFeedback(key, notice) {
    root._backgroundFeedback(LibraryFeedback.forDisplay(notice, root._tr,
      Registry.getPluginManifest(key)?.name || notice.title));
  }

  function _shellSelection(key, path) {
    return new Promise((resolve, reject) => {
      const requestId = "playground-" + (++root._requestSequence);
      const callback = result => {
        if (!result?.ok) {
          reject(new Error(result?.error?.code || result?.error || root._tr("errors.selection")));
          return;
        }
        if (result.pluginKey !== key || result.requestId !== requestId
            || (path && result.requestedRevisionId !== path)
            || !["loaded", "unchanged", "selected-not-loaded"].includes(result.outcome)
            || (path && result.outcome !== "selected-not-loaded" && result.servingRevisionId !== path)) {
          reject(new Error(root._tr("errors.selection")));
          return;
        }
        resolve(result);
      };
      if (path)
        Service.setPluginWorkingCopy(key, path, root.pluginApi.pluginId, callback, {requestId});
      else
        Service.clearPluginWorkingCopy(key, callback, {ownerPluginId: root.pluginApi.pluginId, requestId});
    });
  }

  function _publish(key, repo, hash, meta, notify) {
    const old = _selection[key];
    return repo.revision(hash).then(path => root._shellSelection(key, path).then(() => {
      root._setSelection(key, path, meta);
      // A newly served fork may have missed an unclaimed version change
      // during its first snapshot. Reconcile at selection, not after pruning.
      if (meta && root._replayComplete)
        root._enqueueCatchUp(key);
      return repo.retain([path, old]).then(() => path, error => {
        root._report(key, error.message, notify);
        return path;
      });
    }, error => repo.removeWorktree(path).then(() => { throw error; }, cleanup => {
      root._report(key, cleanup.message, notify);
      throw error;
    })));
  }

  function _busy(key, value) {
    const next = Object.assign({}, busyPlugins);
    if (value)
      next[key] = true;
    else
      delete next[key];
    busyPlugins = next;
  }

  function _operation(key, action, internal, readOnly, notify, enqueue, draftWrite) {
    const request = {action, internal, readOnly, notify};
    if (busyPlugins[key]) {
      if (!enqueue || !ready || _stopping)
        return Promise.resolve({ok: false, error: _tr("errors.busy")});
      const queue = _operationQueue.get(key) || [];
      const pending = draftWrite ? DraftWriteQueue.queueDraftWrite(queue, key, draftWrite.file, draftWrite.snapshot)
        : queue.concat({key});
      // This queue is per plugin, so a new or replaced entry is always last.
      const entry = pending[pending.length - 1];
      if (!entry.receipt) {
        entry.request = request;
        entry.receipt = new Promise(resolve => { entry.resolve = resolve; });
      }
      _operationQueue.set(key, pending);
      return entry.receipt;
    }
    if (!_canRunOperation(key, request))
      return Promise.resolve({ok: false, error: _tr("errors.unavailable")});
    _busy(key, true);
    return _runOperation(key, request, draftWrite?.snapshot);
  }

  function _canRunOperation(key, request) {
    return !_stopping && (ready || request.internal) && _eligible(key);
  }

  function _runOperation(key, request, snapshot) {
    const admitted = _canRunOperation(key, request);
    const receipt = admitted ? Promise.resolve().then(() => request.action(root._repository.forPlugin(key), snapshot))
      .then(value => ({ok: true, value}), error => {
        if (error.draftConflict)
          return {ok: false, error: error.message, draftConflict: error.draftConflict};
        root._report(key, error.message, request.notify);
        return {ok: false, error: error.message};
      }) : Promise.resolve({ok: false, error: _tr("errors.unavailable")});
    return receipt.then(result => {
      root._finishOperation(key, admitted && !request.readOnly);
      return result;
    }, error => {
      // Feedback callbacks can also throw; release ownership on that path.
      root._finishOperation(key, admitted && !request.readOnly);
      throw error;
    });
  }

  function _finishOperation(key, refreshHistory) {
    _advanceOperationQueue(key);
    if (refreshHistory)
      historyChanged(key);
    Qt.callLater(root._drainAll);
  }

  function _advanceOperationQueue(key) {
    const queue = _operationQueue.get(key);
    const next = queue?.shift();
    if (!queue?.length)
      _operationQueue.delete(key);
    // Preserve ownership through the handoff. Even refused work settles via
    // the same completion path, so it cannot strand the next request.
    if (next)
      next.resolve(_runOperation(key, next.request, next.snapshot));
    else
      _busy(key, false);
  }

  function _own(key) {
    if (!_selection[key])
      throw new Error(_tr("errors.not-forked"));
  }

  function _activeFork(key) {
    _own(key);
    if (cleanupPending(key))
      throw new Error(_tr("errors.cleanup-pending"));
  }

  function _editable(key) {
    _activeFork(key);
    if (_gitConflict(key))
      throw new Error(_tr("errors.merge-open"));
  }

  function _restore(key, repo) {
    const path = _selection[key];
    return repo.cleanupPending().then(cleanup => {
      if (cleanup) {
        root._setFlag("_cleanup", key, true);
        return false;
      }
      return repo.exists();
    }).then(exists => {
      if (!exists) {
        if (!root.cleanupPending(key))
          root._setSelection(key, "", null);
        return;
      }
      const select = root._serves(key, path) ? Promise.resolve() : root._shellSelection(key, path).then(() => {
        if (root._replayComplete)
          root._enqueueCatchUp(key);
      });
      return select.then(() => root._recoverDraft(key, repo)).then(() => root._resumeFork(key, repo));
    });
  }

  function _resumeFork(key, repo) {
    return root._recoverConflict(key, repo).then(() => repo.captureTip()).then(receipt =>
      repo.contains(receipt.tip).then(merged => root._meta(key, Object.assign({}, receipt, {pending: !merged}))))
      .then(() => root._resumeUpdate(key, repo)).catch(error => {
      root._setFlag("_paused", key, true);
      throw error;
    });
  }

  function _recoverConflict(key, repo) {
    return Promise.all([repo.mergeHead(), repo.readConflict()]).then(([merging, saved]) =>
      (saved && !merging ? repo.contains(saved.incomingTip) : Promise.resolve(false)).then(included => {
        const state = Repository.conflictRecovery(saved, merging, included);
        if (state === "mismatch")
          throw new Error(root._tr("errors.not-conflicted"));
        if (state === "finished")
          return repo.writeConflict(null);
        if (state === "waiting")
          return root._cancelConflict(key, repo, saved, merging);
        if (state === "active")
          return Promise.all([repo.captureAt(merging), repo.head(), repo.unmerged()]).then(([incoming, base, files]) => {
            root._setConflict(key, root._conflictStatus(root._conflictReceipt(incoming, base), files));
          });
      }));
  }

  function _serves(key, path) {
    const copy = Registry.workingCopySelection(key);
    return copy?.owner === pluginApi.pluginId && copy.dir === path;
  }

  function _enqueueCatchUp(key) {
    if (cleanupPending(key) || !_serves(key, _selection[key]))
      return;
    const version = Registry.getPluginManifest(key)?.version;
    const directory = Registry.getInstalledPluginDir(key);
    if (version && directory)
      _enqueue({pluginId: key, newVersion: version, installedDir: directory}, false);
  }

  function _enqueue(event, claimed) {
    const key = event.pluginId;
    const queue = _events[key] || (_events[key] = []);
    queue.push({event, claimed});
    Qt.callLater(root._drainAll);
  }

  function _setFlag(name, key, value) {
    const flags = Object.assign({}, root[name]);
    if (value)
      flags[key] = true;
    else
      delete flags[key];
    root[name] = flags;
  }

  function _drainAll() {
    for (const key of Object.keys(root._events)) {
      if (!root.ready || root._stopping || root._paused[key] || root.busyPlugins[key]
          || !root.isForked(key) || root.cleanupPending(key) || !root._eligible(key))
        continue;
      let next = root._events[key]?.[0];
      // This comparison is against the receipt already loaded by restore or
      // capture, never startup state. Don't start a busy operation for a no-op.
      while (next && !next.claimed && next.event.newVersion === root._upstream[key]?.version) {
        root._consumeCapture(key);
        next = root._events[key]?.[0];
      }
      if (next)
        root.retryUpdate(key);
    }
  }

  function _consumeCapture(key) {
    const queue = root._events[key];
    queue.shift();
    if (!queue.length)
      delete root._events[key];
  }

  function retryUpdate(key, notify = notice => root._backgroundUpdateFeedback(key, notice)) {
    return _operation(key, repo => {
      root._activeFork(key);
      const queue = root._events[key];
      const capture = queue?.length ? root._importUpdate(key, repo, queue[0]).then(() => {
        // The Git receipt settles capture even if the shell rejects publication.
        root._consumeCapture(key);
      }) : Promise.resolve();
      return capture.then(() => root._resumeUpdate(key, repo, notify)).then(path => {
        root._setFlag("_paused", key, false);
        return path;
      }, error => {
        root._setFlag("_paused", key, true);
        throw error;
      });
    }, false, false, notify);
  }

  function _setConflict(key, value) {
    if (value)
      _setDraftConflict(key, null);
    const next = Object.assign({}, _alerts);
    if (value)
      next[key] = value;
    else
      delete next[key];
    _alerts = next;
  }

  function _importUpdate(key, repo, entry) {
    const {event, claimed} = entry;
    if (claimed && (!Number.isSafeInteger(event.activationId) || event.activationId <= 0 || typeof event.acknowledge !== "function"))
      throw new Error("Invalid claimed update receipt");
    return repo.captureUpdate(event.installedDir, event.newVersion, claimed ? event.activationId : 0).then(receipt => {
      const meta = root._upstream[key];
      if (meta?.tip !== receipt.tip)
        root._meta(key, Object.assign({}, meta, receipt, {pending: true}));
      if (claimed)
        event.acknowledge();
    });
  }

  function _publishHead(key, repo, notify) {
    // Only legacy saves and upstream merges can leave a newer branch tip.
    // Explicit Apply candidates stay off the branch until a native receipt.
    if (!root._selection[key])
      return Promise.resolve();
    return root._recoverDraft(key, repo).then(() => repo.head()).then(hash => {
      const path = root._selection[key];
      return path?.endsWith("-" + hash.slice(0, 12)) && root._serves(key, path)
        ? path : root._publish(key, repo, hash, undefined, notify);
    });
  }

  function _resumeUpdate(key, repo, notify) {
    if (root._gitConflict(key)?.waiting)
      return Promise.resolve(root._selection[key]);
    return root._publishHead(key, repo, notify).then(() => root._mergePending(key, repo, notify))
      .then(() => root._selection[key]);
  }

  function _mergePending(key, repo, notify = root._backgroundFeedback) {
    const meta = _upstream[key];
    if (!meta?.pending || root._gitConflict(key))
      return Promise.resolve();
    return repo.oldestPending(meta.tip).then(tip => {
      if (!tip) {
        root._meta(key, Object.assign({}, meta, {pending: false}));
        return;
      }
      return Promise.all([repo.captureAt(tip), repo.head()]).then(([incoming, base]) => repo.merge(tip).then(files => {
        if (!files.length)
          return root._resumeUpdate(key, repo, notify);
        root._setConflict(key, root._conflictStatus(root._conflictReceipt(incoming, base), files));
        notify({kind: "warning", title: root._tr("panel.title"), description: root._tr("panel.conflict-toast", {
          plugin: Registry.getPluginManifest(key)?.name || key, version: incoming.version
        })});
      }));
    });
  }

  function forkablePlugins() {
    if (!supported)
      return [];
    return Registry.getAllInstalledPluginIds().filter(key => root._eligible(key)).map(key => {
      const manifest = Registry.getPluginManifest(key);
      return {pluginId: key, name: manifest.name || manifest.id, version: manifest.version,
        source: Registry.getSourceNameByUrl(Registry.getPluginSourceUrl(key)) || ""};
    }).sort((a, b) => a.name.localeCompare(b.name));
  }

  function isForked(key) { return !!_selection[key]; }
  function cleanupPending(key) { return !!_cleanup[key]; }
  function updatePaused(key) { return !!_paused[key]; }
  function _gitConflict(key) { return _alerts[key] || null; }
  function conflict(key) { return _gitConflict(key) || _draftAlerts[key] || null; }

  function libraryStatus(key) {
    if (_fileItem(key))
      return {forked: _fileHistory.has(key), serving: true, enabled: true, busy: false,
        cleanup: false, paused: false, conflict: _fileConflicts[key] ?? null,
        missing: !!_diskStates[key]?.missing,
        readFailed: !!_diskStates[key]?.error,
        writeBlocked: !!root.fileWriteBlock(key) || !!_diskStates[key]?.error};
    const selected = _selection[key];
    return {forked: !!selected, serving: !!selected && _serves(key, selected),
      enabled: Registry.isPluginEnabled(key), busy: !!busyPlugins[key],
      cleanup: cleanupPending(key), paused: updatePaused(key), conflict: conflict(key)};
  }

  function fork(key, notify) {
    return _operation(key, repo => {
      if (root.isForked(key) || Registry.pluginWorkingCopy(key))
        throw new Error(root._tr("errors.already-forked"));
      return root._ensureLocalFork(key, repo).then(() => root._recoverDraft(key, repo))
        .then(draft => root._checkDraftBase(key, repo, draft)).then(({receipt, base}) =>
          root._publish(key, repo, base, Object.assign({}, receipt, {merging: null, pending: false}), notify)).catch(error => {
        if (Registry.pluginWorkingCopy(key).startsWith(repo.revisions + "/"))
          throw error;
        // Never tear down a local fork already holding an editor draft.
        return repo.recoverDraft().then(draft => draft || root._draftBuffers.has(key) ? null : repo.drop())
          .then(() => { throw error; }, cleanup => {
          root._report(key, cleanup.message, notify);
          throw error;
        });
      });
    }, false, false, notify);
  }

  function editorPlugins() {
    return forkablePlugins().filter(row => {
      const entries = Registry.getPluginManifest(row.pluginId)?.entryPoints || {};
      return _previewRoles.some(role => entries[role]);
    }).map(row => {
      const key = row.pluginId;
      const id = Registry.getPluginManifest(key).id;
      const installed = Registry.getInstalledPluginDir(key);
      return Object.assign(row, {
        enabled: Registry.isPluginEnabled(key),
        example: id === "playground-example-clock" || id === "playground-example-weather",
        previewDirectory: installed || ""
      });
    }).sort((a, b) => Number(b.example) - Number(a.example) || a.name.localeCompare(b.name));
  }

  function _ensureLocalFork(key, repo) {
    if (root.cleanupPending(key))
      throw new Error(root._tr("errors.cleanup-pending"));
    const copy = Registry.workingCopySelection(key);
    if (copy && copy.owner !== root.pluginApi.pluginId)
      throw new Error(root._tr("errors.already-forked"));
    return repo.exists().then(exists => exists ? repo.captureTip()
      : repo.create(Registry.getInstalledPluginDir(key), Registry.getPluginManifest(key).version));
  }

  function ensureLocalFork(key) {
    return _operation(key, repo => root._ensureLocalFork(key, repo), false, false, undefined, true);
  }

  function appliedDirectory(key) {
    return _fileItem(key)?.folder || _selection[key] || Registry.getInstalledPluginDir(key);
  }

  function _inspectPreviewRevision(directory, entry, excluded, generation) {
    const request = JSON.stringify({entry, excluded, generation});
    return _run(["python3", pluginApi.pluginDir + "/preview_admission.py", directory], null, request).then(result => {
      const receipt = JSON.parse(result.text);
      if (receipt.generation !== generation || typeof receipt.admitted !== "boolean"
          || typeof receipt.reason !== "string" || typeof receipt.file !== "string"
          || (receipt.admitted && !Array.isArray(receipt.sources))
          || (receipt.functionEffects !== undefined && (receipt.functionEffects === null
            || typeof receipt.functionEffects !== "object" || Array.isArray(receipt.functionEffects)
            || !Object.values(receipt.functionEffects).every(value => value === "reads" || value === "changes")))
          || (receipt.reflectionSafe !== undefined && typeof receipt.reflectionSafe !== "boolean"))
        throw new Error("Invalid preview admission receipt");
      if (receipt.inspectionScripts !== undefined && (!Array.isArray(receipt.inspectionScripts)
          || !receipt.inspectionScripts.every(path => typeof path === "string" && /\.m?js$/.test(path))))
        throw new Error("Invalid inspection source paths");
      receipt.functionEffects = receipt.functionEffects ?? {};
      receipt.reflectionSafe = receipt.reflectionSafe ?? false;
      return receipt;
    });
  }

  function previewEntries(key) {
    const item = _fileItem(key);
    if (item)
      return {desktopWidget: item.name};
    return Object.assign({}, Registry.getPluginManifest(key)?.entryPoints);
  }

  function previewCurrent(key, staged) {
    const item = _fileItem(key);
    if (item)
      return staged.directory === item.folder && staged.declaration === Preview.declaration(previewEntries(key));
    return _eligible(key) && staged.directory === appliedDirectory(key)
      && staged.declaration === Preview.declaration(previewEntries(key));
  }

  function _readOptionalJson(directory, file) {
    return root._fs(["read-optional", directory, file])
      .then(result => JSON.parse(JSON.parse(result.text) || "null")).catch(() => null);
  }

  function _legacyPreviewSettings(key, defaults) {
    const api = Service.getPluginAPI(key);
    if (!api?.pluginDir || !api.settingsContext)
      return defaults;
    return root._readOptionalJson(api.pluginDir, "manifest.json").then(manifest => {
      if (Service.getPluginAPI(key) !== api || !api.settingsContext.current()
          || manifest?.id !== api.manifest?.id || manifest?.version !== api.manifest?.version)
        return defaults;
      return PreviewInputs.legacySettings(api.settingsContext.appliedSettings, manifest.metadata, defaults);
    });
  }

  function previewInputs(key, outputName, roles) {
    const defaults = Registry.getPluginManifest(key)?.metadata?.defaultSettings ?? {};
    const request = typeof Service["requestSettingsSnapshot"] === "function"
      ? (placement, deliver) => Service["requestSettingsSnapshot"](key, placement, deliver) : null;
    const selected = request && roles.includes("barWidget")
      ? PreviewInputs.previewPlacement(Service.pluginSurfaces(key), outputName) : null;
    const settings = PreviewInputs.snapshotSettings(request, selected, roles.some(role => role !== "barWidget"),
      () => root._legacyPreviewSettings(key, defaults), defaults);
    return root._previewTranslations(key, settings);
  }

  function _previewTranslations(key, settings) {
    const language = pluginApi.currentLanguage || "en";
    const target = Service.getPluginAPI(key);
    const version = target?.translationVersion;
    const directory = Registry.getPluginDir(key);
    const loaded = target ? {language: target.currentLanguage, primary: target.pluginTranslations,
      fallback: target.pluginFallbackTranslations} : null;
    const translation = PreviewInputs.translationSnapshot(language, loaded, code =>
      root._readOptionalJson(directory, "i18n/" + code + ".json"));
    return Promise.all([settings, translation]).then(([values, translations]) => {
      // The target bundle and the window's language may publish in either
      // order. Keep serving the previous revision until they agree again.
      const current = Service.getPluginAPI(key);
      if (translations === null || (pluginApi.currentLanguage || "en") !== language || current !== target
          || current?.translationVersion !== version || Registry.getPluginDir(key) !== directory)
        return null;
      return Object.assign(values, {translations});
    });
  }

  function _previewDraftChanges(draft, entries) {
    return Preview.draftChanges(draft.changes, _previewExclusions(entries));
  }

  function _previewExclusions(entries) {
    return Object.keys(entries).filter(name => !_previewRoles.includes(name))
      .map(name => entries[name]).filter(name => typeof name === "string" && !!name);
  }

  function _previewRelease(remove) {
    let release;
    return () => release || (release = remove().catch(error => {
      release = undefined;
      throw error;
    }));
  }

  function _markIslandSources(revision, admissions, entry) {
    const paths = Preview.inspectionSources(admissions);
    if (entry && !paths.includes(entry))
      paths.push(entry);
    if (!paths.length)
      return Promise.resolve({columns: {}, sources: {}});
    return root._fs(["read-sources", revision], JSON.stringify(paths)).then(result => {
      const sources = JSON.parse(result.text);
      const qml = Object.create(null);
      for (const file of Preview.admittedSources(admissions))
        qml[file] = sources[file];
      const marked = Preview.markSources(qml);
      const inspection = {columns: marked.columns, sources};
      return Object.keys(marked.changes).length
        ? root._fs(["overlay", revision], JSON.stringify(marked.changes)).then(() => inspection)
        : inspection;
    });
  }

  function _fileApiLines(sources) {
    return _run(["python3", "-B", pluginApi.pluginDir + "/file_notices.py"], null, JSON.stringify(sources))
      .then(result => JSON.parse(result.text), () => ({}));
  }

  function inspectionData() {
    if (!_inspectionData) {
      const load = (directory, file) => root._fs(["read-optional", directory, file])
        .then(result => JSON.parse(JSON.parse(result.text) || "{}"))
        .catch(() => ({}));
      const plugin = root.pluginApi.pluginDir;
      const shell = Quickshell.shellDir;
      _inspectionData = Promise.all([load(plugin, "type_hints.json"), load(plugin, "type_hints.qt-docs.json"),
        load(plugin, "lazy_properties.json"), load(plugin, "service_effects.json"),
        root._fs(["inspection-shell", shell]).then(result => JSON.parse(result.text), () => ({}))])
        .then(([hints, docs, lazy, effects, shellSources]) => ({hints: Object.assign({}, hints.hints, docs.hints),
          lazy: lazy.types ?? {}, effects, sources: shellSources.sources ?? {}, shellPaths: shellSources.paths ?? []}));
    }
    return _inspectionData;
  }

  // Capture and inspect a private generation in the same per-plugin queue as
  // writes. Only this frozen root can be handed to the island hosts.
  function stageIslandPreview(key) {
    if (_fileItem(key))
      return _operateFile(key, root._stageFilePreview);
    return _operation(key, repo => {
      const entries = root.previewEntries(key);
      const directory = root.appliedDirectory(key);
      const generation = ++root._previewSequence;
      const declaration = Preview.declaration(entries);
      const excluded = root._previewExclusions(entries);
      return root._recoverDraft(key, repo).then(draft => {
        const path = draft ? repo.stageDraftGeneration(draft, root._previewDraftChanges(draft, entries))
          : repo.stageAppliedPreview(directory);
        return path.then(revision => {
          const release = root._previewRelease(() => draft ? repo.removeWorktree(revision)
            : root._fs(["remove-preview", revision]));
          const roles = root._previewRoles.filter(role => typeof entries[role] === "string" && !!entries[role]);
          return Promise.all(roles.map(role => root._inspectPreviewRevision(revision, entries[role], excluded, generation)
            .then(receipt => [role, receipt], () => [role, {admitted: false, reason: "unknown", file: entries[role], generation}]))
          ).then(results => {
            const admissions = {};
            for (const [role, receipt] of results)
              admissions[role] = receipt;
            // Admission sees the original source. Only this disposable root,
            // never the draft journal or the Apply/Library path, gets markers.
            return root._markIslandSources(revision, admissions).then(inspection => ({root: revision, release,
              directory, generation, declaration, admissions, columns: inspection.columns, sources: inspection.sources,
              draft: draft ? {id: draft.id, generation: draft.generation} : null}));
          }).catch(error => release().then(() => { throw error; }));
        });
      });
    }, false, true, undefined, true);
  }

  function _stageFilePreview(store, repo, item) {
    const generation = ++_previewSequence;
    const declaration = Preview.declaration(previewEntries(item.key));
    return store.recover().then(draft => store.stage(draft).then(({path: revision, neighbours}) => {
      root._fileWatcher(item.key)?.rearmNeighbours(neighbours);
      const release = root._previewRelease(() => root._fs(["remove-preview", revision]));
      return root._inspectPreviewRevision(revision, item.name, [], generation)
        .catch(() => ({admitted: false, reason: "unknown", file: item.name, generation}))
        .then(receipt => {
          const admissions = {desktopWidget: receipt};
          return root._markIslandSources(revision, admissions, item.name).then(inspection =>
            root._fileApiLines(inspection.sources).then(pluginApiLines => ({root: revision, release,
              directory: item.folder, generation, declaration, admissions, fileItem: true, columns: inspection.columns,
              sources: inspection.sources, pluginApiLines, draft: draft ? {id: draft.id, generation: draft.generation} : null})));
        }).catch(error => release().then(() => { throw error; }));
    }));
  }

  // Inspect only. These receipts intentionally do not confer a mountable
  // root: installed versions can be replaced/pruned outside this operation.
  function inspectPreviewTree(key, role) {
    return _operation(key, () => {
      const entries = Registry.getPluginManifest(key)?.entryPoints || {};
      const selected = role ?? root._previewRoles.find(name => entries[name]);
      const entry = entries[selected];
      const directory = root.appliedDirectory(key);
      const generation = ++root._previewSequence;
      if (!root._previewRoles.includes(selected) || typeof entry !== "string" || !entry)
        return {admitted: false, reason: "entry-role", file: "", generation};
      const excluded = root._previewExclusions(entries);
      return root._inspectPreviewRevision(directory, entry, excluded, generation).then(receipt => {
        if (directory !== root.appliedDirectory(key))
          return {admitted: false, reason: "changed", file: entry, generation};
        return receipt;
      });
    }, false, true, undefined, true).then(result => result.ok ? result.value
      : {admitted: false, reason: "unknown", file: ""});
  }

  function _filePaths(directory) {
    return root._fs(["list-files", directory]).then(result => JSON.parse(result.text));
  }

  function _effectiveFiles(key, repo, applied) {
    return Promise.all([root._recoverDraft(key, repo), applied])
      .then(([draft, paths]) => EditorFiles.paths(paths, draft));
  }

  function files(key) {
    return _operation(key, repo => root._effectiveFiles(key, repo, root._filePaths(root.appliedDirectory(key))),
                      false, true, undefined, true);
  }

  function openEditorFiles(key) {
    return _operation(key, repo => {
      const entries = Registry.getPluginManifest(key)?.entryPoints || {};
      const installedDir = Registry.getInstalledPluginDir(key);
      const appliedDir = root.appliedDirectory(key);
      const applied = root._filePaths(appliedDir);
      return Promise.all([root._effectiveFiles(key, repo, applied), repo.exists()]).then(([paths, forked]) => {
        if (!forked)
          return EditorFiles.project(paths, entries, new Set(), false);
        const installed = installedDir === appliedDir ? applied : root._filePaths(installedDir);
        return Promise.all([repo.shippedPaths(), installed]).then(([history, current]) =>
          EditorFiles.project(paths, entries, new Set(history.concat(current)), true));
      });
    }, false, true, undefined, true);
  }

  function readFile(key, rel) {
    const item = _fileItem(key);
    if (item)
      return _operateFile(key, store => {
        if (item.name !== rel)
          throw new Error(root._tr("errors.unavailable"));
        return store.recover().then(store.document);
      }).then(result => result.ok ? {ok: true, value: result.value.text, fileBase: result.value.base} : result);
    return _operation(key, repo => root._recoverDraft(key, repo).then(draft => {
      if (Object.prototype.hasOwnProperty.call(draft?.changes || {}, rel)) {
        if (draft.changes[rel] === null)
          throw new Error(root._tr("errors.unavailable"));
        return draft.changes[rel];
      }
      return root._fs(["read", root.appliedDirectory(key), rel]).then(result => JSON.parse(result.text));
    }), false, true, undefined, true);
  }

  function readMergeFile(key, rel) {
    return _operation(key, repo => {
      root._activeConflict(key, rel);
      return repo.read(rel);
    }, false, true, undefined, true);
  }

  function _recoverDraft(key, repo) {
    if (_draftBuffers.has(key))
      return Promise.resolve(_draftBuffers.get(key));
    return repo.recoverDraft().then(draft => draft && !root.cleanupPending(key)
      ? root._recoverAcceptedDraft(key, repo, draft) : draft);
  }

  function _recoverAcceptedDraft(key, repo, draft) {
    return repo.draftCandidate(draft).then(hash => {
      if (!hash)
        return draft;
      return repo.contains(hash).then(landed => {
        // Once on the editable branch, even a newer selected revision cannot
        // turn an accepted draft back into an interrupted publication.
        if (landed)
          return root._clearAppliedDraft(key, repo).then(() => null);
        const selected = root._selection[key];
        if (!selected?.endsWith("-" + hash.slice(0, 12)) || !root._serves(key, selected))
          return draft;
        // An exact serving receipt is required to resume the fast-forward.
        return repo.revisionHash(selected).then(current => current === hash
          ? root._acceptDraft(key, repo, draft, hash).then(() => null) : draft);
      });
    });
  }

  function recoverDraft(key) {
    if (_fileItem(key))
      return _operateFile(key, store => store.recover());
    return _operation(key, repo => root._recoverDraft(key, repo), false, true, undefined, true);
  }

  function _writeDraft(key, repo, draft, buffer = true) {
    if (buffer)
      root._draftBuffers.set(key, draft ? Object.assign({}, draft, {persisted: false}) : null);
    return repo.recordDraft(draft).then(() => {
      root._draftBuffers.delete(key);
      root.draftChanged(key);
      return draft;
    }, error => {
      root.draftChanged(key);
      throw error;
    });
  }

  function _canDropDraftEdit(key, repo, base, rel, content, before) {
    if (content !== before)
      return Promise.resolve(false);
    // Deleting an addition cancels it. Text equality alone only means no-op
    // when the current target still has the same immutable entry.
    if (content === null)
      return Promise.resolve(true);
    if (!root._draftTargetReady(key))
      return Promise.resolve(false);
    return Promise.resolve().then(() => root._draftTarget(key, repo)).then(target => target.base === base ||
      repo.compareDraft({base, changes: {[rel]: content}}, target.base)
        .then(comparison => !comparison.files.length)).catch(() => false);
  }

  function _draftChange(key, repo, draft, base, rel, content, mode) {
    const changes = Object.assign(Object.create(null), draft?.changes);
    const known = Object.prototype.hasOwnProperty.call(changes, rel);
    return repo.readDraftPath(base, rel).then(before => {
      const text = known ? changes[rel] : before;
      if (mode === "new" && (text !== null || !/^(?:[A-Za-z_][\w-]*\/)*[A-Z][A-Za-z0-9_]*\.qml$/.test(rel)))
        throw new Error("Expected a unique QML component name");
      if (mode !== "new" && text === null)
        throw new Error(root._tr("errors.unavailable"));
      const provenance = mode === "delete" || mode === "new"
        ? repo.shippedPath(rel).then(shipped => shipped || root._filePaths(Registry.getInstalledPluginDir(key))
            .then(paths => paths.includes(rel))) : Promise.resolve(false);
      return provenance.then(shipped => {
        if (shipped)
          throw new Error("File belongs to a shipped version: " + rel);
        return root._canDropDraftEdit(key, repo, base, rel, content, before);
      }).then(drop => {
        if (drop)
          delete changes[rel];
        else
          changes[rel] = content;
        return changes;
      });
    });
  }

  function _changeDraft(key, rel, content, mode) {
    const edit = mode === "edit";
    return _operation(key, (repo, snapshot) => {
      const text = edit ? snapshot : content;
      if (root.cleanupPending(key) || typeof rel !== "string" || (mode !== "delete" && typeof text !== "string"))
        throw new Error(root._tr("errors.unavailable"));
      // Refuse deletion of a shipped install without creating a fork.
      const exists = repo.exists().then(forked => {
        if (!forked && mode === "delete")
          throw new Error("Only added files can be deleted");
        return root._ensureLocalFork(key, repo);
      });
      return exists.then(() => root._recoverDraft(key, repo))
        .then(draft => root._persistDraftEdit(key, repo, draft, rel, text, mode))
        .then(draft => root._reconcileDraftEdit(key, repo, draft));
    }, false, false, undefined, true, edit ? {file: rel, snapshot: content} : undefined);
  }

  function _persistDraftEdit(key, repo, draft, rel, content, mode) {
    const path = _selection[key];
    const original = draft ? Promise.resolve(draft.base) : path ? repo.revisionHash(path) : repo.head();
    return original.then(base => root._draftChange(key, repo, draft, base, rel, content, mode).then(changes => {
      root._setDraftConflict(key, null);
      if (!Object.keys(changes).length)
        return root._writeDraft(key, repo, null);
      const id = draft ? Promise.resolve(draft.id) : repo.nextDraftId();
      return id.then(value => root._writeDraft(key, repo, {base, id: value,
        generation: (draft?.generation || 0) + 1, changes}));
    }));
  }

  function _reconcileDraftEdit(key, repo, draft) {
    if (!draft || !root.isForked(key) || !root._draftTargetReady(key))
      return draft;
    return root._draftTarget(key, repo).then(target => root._prepareDraft(key, repo, draft, target)
      .then(prepared => prepared.conflict
        ? Object.assign({}, draft, {resolveTip: prepared.conflict.incomingTip}) : prepared.draft)).catch(error => {
      // Typing was already kept on disk. An unavailable target or a failed
      // carry leaves that generation intact and can be retried by Apply.
      root._report(key, error.message);
      return draft;
    });
  }

  function recordDraft(key, rel, text, observed) {
    const item = _fileItem(key);
    if (item)
      return item.name === rel && ready && !_stopping ? _queueFileDraft(item, text, observed)
        : Promise.resolve({ok: false, error: _tr("errors.unavailable")});
    return _changeDraft(key, rel, text, "edit");
  }
  function newFile(key, rel, text = "import QtQuick\n\nItem {}\n") { return _changeDraft(key, rel, text, "new"); }
  function deleteAddedFile(key, rel) { return _changeDraft(key, rel, null, "delete"); }

  function _draftGeneration(key, repo, id, generation) {
    return root._recoverDraft(key, repo).then(draft => {
      if (!draft || draft.id !== id || draft.generation !== generation || draft.persisted === false)
        throw new Error("The draft changed or was not kept on disk");
      return draft;
    });
  }

  function stageDraftGeneration(key, id, generation) {
    return _operation(key, repo => root._draftGeneration(key, repo, id, generation).then(draft => {
      const changes = root._previewDraftChanges(draft, root.previewEntries(key));
      return repo.stageDraftGeneration(draft, changes).then(path => ({root: path,
        release: root._previewRelease(() => repo.removeWorktree(path))}));
    }), false, true, undefined, true);
  }

  function _acceptDraft(key, repo, draft, hash) {
    return repo.acceptBatch(draft, hash).then(() => root._clearAppliedDraft(key, repo))
      .then(() => root.draftChanged(key));
  }

  function _clearAppliedDraft(key, repo) {
    return repo.recordDraft(null).catch(error => {
      // Cleanup can be retried; it cannot undo an accepted native revision.
      root._report(key, error.message);
    });
  }

  function _draftTargetReady(key) {
    return !root._events[key]?.length && !root._gitConflict(key) && !root.updatePaused(key);
  }

  function _draftTarget(key, repo) {
    const unavailable = "An installed update has not been mixed into this version";
    if (!root._draftTargetReady(key))
      throw new Error(unavailable);
    const version = Registry.getPluginManifest(key).version;
    const directory = Registry.getInstalledPluginDir(key);
    const selected = _selection[key] || "";
    // Only a local-only fork cannot have claimed activations. For selected
    // forks the normal interceptor exclusively orders captures and acks.
    const capture = selected ? repo.captureTip() : repo.captureUpdate(directory, version, 0);
    return capture.then(receipt => Promise.all([repo.contains(receipt.tip), repo.head(),
      selected ? repo.revisionHash(selected) : ""]).then(([included, head, applied]) => {
        if (!root._draftTargetReady(key) || receipt.version !== Registry.getPluginManifest(key)?.version
            || directory !== Registry.getInstalledPluginDir(key) || selected !== (root._selection[key] || "")
            || (selected && (!included || head !== applied || !root._serves(key, selected))))
          throw new Error(unavailable);
        return {base: included ? head : receipt.tip, advance: !included, head, receipt, directory, selected};
      }));
  }

  function _checkDraftBase(key, repo, draft) {
    return root._draftTarget(key, repo).then(target => root._prepareDraft(key, repo, draft, target).then(prepared => {
      if (prepared.conflict) {
        const error = new Error("The applied version also changed " + prepared.conflict.files.join(", "));
        error.draftConflict = prepared.conflict.incomingTip;
        throw error;
      }
      const advance = target.advance ? repo.advanceLocalFork(target.base) : Promise.resolve();
      return advance.then(() => ({draft: prepared.draft, receipt: target.receipt, base: target.base}));
    }));
  }

  function _prepareDraft(key, repo, draft, target) {
    if (!draft || draft.base === target.base)
      return Promise.resolve({draft});
    const current = _draftAlerts[key];
    if (current && Repository.sameDraftTarget(current.target, target)
        && Repository.sameDraftGeneration(current.draft, draft))
      return Promise.resolve({conflict: current});
    return repo.compareDraft(draft, target.base).then(comparison => {
      if (comparison.files.length) {
        const conflict = {kind: "draft", incomingTip: "draft-" + (++root._draftConflictSequence),
          upstreamVersion: target.receipt.version, files: comparison.files, target, draft, comparison,
          changes: Object.assign(Object.create(null), draft.changes)};
        root._setDraftConflict(key, conflict);
        return {conflict};
      }
      return root._rebaseDraft(key, repo, draft, target.base, draft.changes).then(draft => ({draft}));
    });
  }

  function _rebaseDraft(key, repo, draft, base, changes) {
    const next = Repository.rebasedDraft(draft, base, changes);
    const checked = next ? repo.validateDraftChanges(next) : Promise.resolve();
    return checked.then(() => root._writeDraft(key, repo, next, false)).then(saved => {
      root._setDraftConflict(key, null);
      return saved;
    });
  }

  function _setDraftConflict(key, value) {
    if (!value && !_draftAlerts[key])
      return;
    const next = Object.assign({}, _draftAlerts);
    if (value)
      next[key] = value;
    else
      delete next[key];
    _draftAlerts = next;
  }

  function _activeDraftConflict(key, rel, tip) {
    const current = _draftAlerts[key];
    if (!current || current.incomingTip !== tip || !root._draftTargetReady(key)
        || (rel !== undefined && !current.files.includes(rel)))
      throw new Error(root._tr("errors.not-conflicted"));
    return current;
  }

  function _resolveDraftConflict(key, repo, current, rel, text) {
    if (!Repository.isDraftResolution(text))
      throw new Error(root._tr("errors.not-conflicted"));
    return repo.resolveDraftPath(current.target.base, current.comparison, rel, text)
      .then(choice => {
        const changes = Object.assign(Object.create(null), current.changes);
        if (choice.drop)
          delete changes[rel];
        else
          changes[rel] = choice.text;
        const files = current.files.filter(file => file !== rel);
        root._setDraftConflict(key, Object.assign({}, current, {files, changes}));
        return files;
      });
  }

  function _completeDraftConflict(key, repo, current) {
    const {draft, files, target, comparison, changes} = current;
    if (files.length)
      throw new Error(root._tr("errors.unresolved"));
    return root._draftGeneration(key, repo, draft.id, draft.generation)
      .then(() => root._draftTarget(key, repo)).then(latest => {
        if (!Repository.sameDraftTarget(target, latest))
          throw new Error("The applied version changed while resolving the draft");
        // No checkout, candidate or selection changes before explicit Apply.
        return root._rebaseDraft(key, repo, draft, target.base, changes).then(() => {
          root.draftReconciled(key, comparison.files);
          return root.appliedDirectory(key);
        });
      });
  }

  function applyDraft(key, id, generation, notify) {
    if (_fileItem(key))
      return applyFile(key, id, generation);
    return _operation(key, repo => root._draftGeneration(key, repo, id, generation)
      .then(draft => root._checkDraftBase(key, repo, draft)).then(({draft, receipt}) => repo.saveBatch(draft).then(hash => {
        if (!hash)
          return repo.recordDraft(null).then(() => {
            root.draftChanged(key);
            return root.appliedDirectory(key);
          });
        const meta = Object.assign({}, receipt, {pending: false, merging: null});
        return root._publish(key, repo, hash, meta, notify).then(path =>
          root._acceptDraft(key, repo, draft, hash).then(() => path));
      })), false, false, notify, true);
  }

  function _fileWriteSnapshot(store, item, expected) {
    return root._captureFile(store, item).then(({snapshot, change, written}) => {
      if (change.clash)
        throw new Error(root.fileWriteBlock(item.key));
      if (written || change.kind === "outside" || !FileDrafts.sameDraft(change.draft, expected))
        throw new Error(root._tr("errors.file-write-stale"));
      return snapshot;
    });
  }

  function _publishFile(store, item, snapshot, candidate, content, draft, keepDraft = false, conflict = undefined) {
    return store.publish(snapshot, candidate, content, draft, keepDraft, conflict).then(({error}) => {
      if (error) {
        root._fileCaptureFailed(item.key, error);
      } else {
        if (root._diskStates[item.key]?.missing)
          root._setDiskState(item.key, Object.assign({}, root._diskStates[item.key], {missing: false}));
        root._queueFile(item, next => root._captureFile(next, item));
      }
    });
  }

  function applyFile(key, id, generation) {
    return _operateFile(key, (store, repo, item) => store.recover().then(draft => {
      if ((draft?.id ?? null) !== id || (draft?.generation ?? 0) !== generation)
        throw new Error(root._tr("errors.file-write-stale"));
      return root._fileWriteSnapshot(store, item, draft).then(snapshot => {
        if (!draft && snapshot.content !== null)
          throw new Error(root._tr("errors.file-write-stale"));
        return store.document(draft).then(({text}) => repo.create(() => snapshot.content ?? text)
          .then(() => repo.prepareSave(text)).then(candidate => root._publishFile(store, item, snapshot, candidate, text, draft)));
      });
    }));
  }

  function _finishFileVersionChange(key, result, present, reread = false) {
    if (result.ok) {
      if (present !== undefined)
        _fileHistory = FileItems.setHistory(_fileHistory, key, present);
      historyChanged(key);
      draftChanged(key);
      if (reread)
        draftReconciled(key, [_fileItem(key).name]);
    }
    return result;
  }

  function restoreFileVersion(key, commit) {
    return _operateFile(key, (store, repo, item) => {
      if (typeof commit !== "string" || !/^[0-9a-f]{40}$/.test(commit))
        throw new Error(root._tr("errors.invalid-revision"));
      return store.recover().then(draft => root._fileWriteSnapshot(store, item, draft)
        .then(snapshot => repo.prepareRevert(commit).then(candidate => repo.blob(candidate.hash)
          .then(content => root._publishFile(store, item, snapshot, candidate, content, draft, true)))));
    });
  }

  function forgetFileVersions(key) {
    return _operateFile(key, (store, repo, item) => {
      return store.forget(() => root._captureFile(store, item)).then(() => {
        root._setDiskState(key, Object.assign({}, root._diskStates[key], {clash: false}));
        root._setFileConflict(item, null);
      });
    })
      .then(result => root._finishFileVersionChange(key, result, false, true));
  }

  function restoreLibraryVersion(key, commit, notify) {
    return _fileItem(key) ? restoreFileVersion(key, commit) : revertTo(key, commit, notify);
  }

  function clearLibraryVersions(key, notify) {
    return _fileItem(key) ? forgetFileVersions(key) : unfork(key, notify);
  }
  function setVersionName(key, commit, name, notify) {
    if (_fileItem(key))
      return _operateFile(key, (store, repo) => root._nameVersion(repo, commit, name))
        .then(result => root._finishFileVersionChange(key, result));
    return _operation(key, repo => {
      root._activeFork(key);
      return root._nameVersion(repo, commit, name);
    }, false, false, notify);
  }

  function _nameVersion(repo, commit, name) {
    if (typeof name !== "string" || /[\r\n\u2028\u2029]/.test(name.trim()))
      throw new Error(root._tr("errors.invalid-version-name"));
    if (typeof commit !== "string" || !/^[0-9a-f]{40}$/.test(commit))
      throw new Error(root._tr("errors.invalid-revision"));
    return repo.setVersionName(commit, name.trim());
  }

  function _historyTime(date, now) {
    const value = new Date(date);
    const clock = Qt.formatDateTime(value, "HH:mm");
    const day = date => Qt.formatDateTime(date, "yyyy-MM-dd");
    if (day(value) === day(now))
      return _tr("versions.today", {time: clock});
    const yesterday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);
    if (day(value) === day(yesterday))
      return _tr("versions.yesterday", {time: clock});
    return Qt.formatDateTime(value, "yyyy-MM-dd HH:mm");
  }

  function formatVersionLabel(row, now = new Date(), restored = null) {
    if (row.name)
      return row.name;
    if (row.kind === "original" && row.version)
      return _tr("versions.original", {version: row.version});
    if (row.kind === "merge" && row.version)
      return _tr("versions.merge", {version: row.version});
    if (row.kind === "restore" && restored)
      return _tr("versions.restore", {version: restored.name || _historyTime(restored.date, now)});
    return _historyTime(row.date, now);
  }

  function history(key, notify) {
    if (_fileItem(key))
      return _operateFile(key, (store, repo) => repo.snapshot().then(applied => applied
        ? Promise.all([repo.history(), store.disk().catch(() => null)]).then(([rows, disk]) =>
          root._labelHistory(rows, disk?.content === applied.content ? applied.hash : "", true)) : []));
    return _operation(key, repo => {
      root._activeFork(key);
      const selected = root._selection[key];
      return Promise.all([repo.history(), root._serves(key, selected) ? repo.revisionHash(selected) : ""])
        .then(([rows, applied]) => root._labelHistory(rows, applied, false));
    }, false, true, notify, true);
  }

  function _labelHistory(rows, applied, file) {
    const now = new Date();
    function fileLabel(row) {
      if (row.name)
        return row.name;
      if (row.kind === "original")
        return root._tr("versions.file-original");
      if (row.kind === "outside")
        return root._tr("versions.file-outside");
      const targets = row.restored ? rows.filter(candidate => candidate.commit.startsWith(row.restored)) : [];
      if (row.kind === "restore" && targets.length === 1)
        return root._tr("versions.restore", {version: fileLabel(targets[0])});
      return root._historyTime(row.date, now);
    }
    return rows.map(row => {
      const targets = row.restored ? rows.filter(candidate => candidate.commit.startsWith(row.restored)) : [];
      return Object.assign(row, {current: row.commit === applied,
        label: file ? fileLabel(row) : root.formatVersionLabel(row, now, targets.length === 1 ? targets[0] : null)});
    });
  }

  function saveFile(key, rel, text) {
    return _operation(key, repo => {
      root._editable(key);
      return root._publishHead(key, repo).then(() => repo.save(rel, text)).then(() => root._publishHead(key, repo));
    });
  }

  function revertTo(key, commit, notify) {
    return _operation(key, repo => {
      root._editable(key);
      if (!/^[0-9a-f]{40}$/.test(commit))
        throw new Error(root._tr("errors.invalid-revision"));
      return root._publishHead(key, repo, notify).then(() => repo.revert(commit)).then(() => root._publishHead(key, repo, notify));
    }, false, false, notify);
  }

  function unfork(key, notify) {
    return _operation(key, repo => {
      root._own(key);
      const clear = root.cleanupPending(key) ? Promise.resolve() : root._shellSelection(key, "").then(() => {
        root._setFlag("_cleanup", key, true);
        delete root._events[key];
        root._setFlag("_paused", key, false);
        root._setConflict(key, null);
      });
      return clear.then(() => repo.markCleanup()).then(() => repo.drop()).then(() => {
        root._draftBuffers.delete(key);
        root._setSelection(key, "", null);
        root._setFlag("_cleanup", key, false);
        root.draftChanged(key);
      });
    }, false, false, notify);
  }

  function _conflictReceipt(incoming, baseTip) {
    return {incomingTip: incoming.tip, upstreamVersion: incoming.version, baseTip, waiting: false, resolutions: []};
  }

  function _conflictStatus(receipt, files) {
    return {incomingTip: receipt.incomingTip, upstreamVersion: receipt.upstreamVersion, baseTip: receipt.baseTip,
      waiting: receipt.waiting, files};
  }

  function _activeConflict(key, rel, tip) {
    root._activeFork(key);
    const current = root._gitConflict(key);
    if (!current || current.waiting || (tip !== undefined && current.incomingTip !== tip)
        || (rel !== undefined && !current.files.includes(rel)))
      throw new Error(root._tr("errors.not-conflicted"));
    return current;
  }

  function _fileConflictAction(key, tip, waiting, action) {
    return _operateFile(key, (store, repo, item) => root._captureFile(store, item).then(state => {
      const {receipt} = state;
      if (!receipt || receipt.tip !== tip || receipt.waiting !== waiting || receipt.disk === null)
        throw new Error(root._tr("conflict.disk-changed"));
      return action(store, repo, item, state);
    }));
  }

  function _updateFileConflict(store, item, receipt) {
    return store.writeConflict(receipt).then(() => root._setFileConflict(item, receipt));
  }

  function saveFileConflictChoices(key, tip, rel, choices) {
    return _fileConflictAction(key, tip, false, (store, repo, item, {receipt}) => {
      if (rel !== item.name || receipt.resolved !== undefined)
        throw new Error(root._tr("errors.not-conflicted"));
      return store.writeConflict(Object.assign({}, receipt, {choices}));
    });
  }

  function conflictFile(key, rel, tip) {
    if (_fileItem(key))
      return _fileConflictAction(key, tip, false, (store, repo, item, {snapshot, change, receipt}) => {
        if (rel !== item.name || receipt.resolved !== undefined)
          throw new Error(root._tr("errors.not-conflicted"));
        return store.inspectConflict(receipt, change.draft, snapshot.content);
      });
    return _operation(key, repo => {
      if (root._routesDraftConflict(key, tip)) {
        const current = root._activeDraftConflict(key, rel, tip);
        return repo.inspectDraftConflict(current.draft, current.comparison, rel)
          .then(contents => repo.splitConflictFile(contents));
      }
      root._activeConflict(key, rel, tip);
      return repo.inspectConflict(rel).catch(() => {
        throw new Error(root._tr("conflict.read-failed"));
      }).then(contents => {
        if (!contents)
          throw new Error(root._tr("errors.not-conflicted"));
        return contents;
      });
    }, false, true, () => {});
  }

  function _activeConflictReceipt(repo, current) {
    return repo.readConflict().then(saved => saved || root._conflictReceipt({tip: current.incomingTip,
      version: current.upstreamVersion}, current.baseTip));
  }

  function resolveFile(key, rel, text, notify, tip) {
    if (_fileItem(key))
      return _fileConflictAction(key, tip, false, (store, repo, item, {receipt}) => {
        if (rel !== item.name || typeof text !== "string")
          throw new Error(root._tr("errors.not-conflicted"));
        return root._updateFileConflict(store, item, Object.assign({}, receipt, {resolved: text})).then(() => []);
      });
    return _operation(key, repo => {
      if (root._routesDraftConflict(key, tip))
        return root._resolveDraftConflict(key, repo, root._activeDraftConflict(key, rel, tip), rel, text);
      const current = root._activeConflict(key, rel, tip);
      if (text !== null && typeof text !== "string")
        throw new Error(root._tr("errors.not-conflicted"));
      return Promise.all([root._activeConflictReceipt(repo, current), repo.fileStages(rel)]).then(([receipt, stages]) => {
        if (!stages)
          throw new Error(root._tr("errors.not-conflicted"));
        return repo.writeConflict(Repository.rememberResolution(receipt, rel, text, stages));
      }).then(() => repo.resolve(rel, text)).then(files => {
        root._setConflict(key, root._conflictStatus(current, files));
        return files;
      });
    }, false, false, notify);
  }

  function _finishConflict(key, repo, notify) {
    return repo.writeConflict(null).then(() => {
      root._setConflict(key, null);
      return root._resumeUpdate(key, repo, notify);
    }).catch(error => {
      root._setFlag("_paused", key, true);
      throw error;
    });
  }

  function completeMerge(key, notify, tip) {
    if (_fileItem(key))
      return _fileConflictAction(key, tip, false, (store, repo, item, {snapshot, change, receipt}) => {
        if (typeof receipt.resolved !== "string")
          throw new Error(root._tr("errors.unresolved"));
        return repo.prepareSave(receipt.resolved).then(candidate =>
          root._publishFile(store, item, snapshot, candidate, receipt.resolved, change.draft,
            false, receipt.tip));
      });
    return _operation(key, repo => {
      if (root._routesDraftConflict(key, tip))
        return root._completeDraftConflict(key, repo, root._activeDraftConflict(key, undefined, tip));
      const current = root._activeConflict(key, undefined, tip);
      if (current.files.length)
        throw new Error(root._tr("errors.unresolved"));
      return repo.contains(current.incomingTip).then(included => included ? null : repo.complete())
        .then(() => root._finishConflict(key, repo, notify));
    }, false, false, notify);
  }

  function _cancelConflict(key, repo, receipt, merging) {
    const waiting = receipt.waiting ? receipt : Object.assign({}, receipt, {waiting: true});
    // Persist the exact incoming object before Git removes MERGE_HEAD.
    const persist = receipt.waiting ? Promise.resolve() : repo.writeConflict(waiting);
    return persist.then(() => {
      root._setConflict(key, root._conflictStatus(waiting, []));
      return merging ? repo.abort() : null;
    }).then(() => root._selection[key]);
  }

  function abortMerge(key, notify, tip) {
    if (_fileItem(key))
      return _fileConflictAction(key, tip, false, (store, repo, item, {receipt}) =>
        root._updateFileConflict(store, item, Object.assign({}, receipt, {waiting: true})));
    return _operation(key, repo => {
      if (root._routesDraftConflict(key, tip))
        return root._abortDraftConflict(key, tip);
      const current = root._activeConflict(key, undefined, tip);
      return Promise.all([root._activeConflictReceipt(repo, current), repo.mergeHead()]).then(([receipt, merging]) => {
        if (merging !== current.incomingTip)
          throw new Error(root._tr("errors.not-conflicted"));
        return root._cancelConflict(key, repo, receipt, merging);
      });
    }, false, false, notify);
  }

  function resumeMerge(key, notify, tip) {
    if (_fileItem(key))
      return _fileConflictAction(key, tip, true, (store, repo, item, {receipt}) =>
        store.resumeConflict(receipt).then(resumed => root._setFileConflict(item, resumed)));
    return _operation(key, repo => {
      root._activeFork(key);
      const current = root._gitConflict(key);
      if (!current?.waiting || (tip !== undefined && current.incomingTip !== tip))
        throw new Error(root._tr("errors.not-conflicted"));
      return Promise.all([repo.readConflict(), repo.mergeHead(), repo.head()]).then(([receipt, merging, base]) => {
        if (!receipt?.waiting || receipt.incomingTip !== current.incomingTip || (merging && merging !== receipt.incomingTip))
          throw new Error(root._tr("errors.not-conflicted"));
        return (merging ? repo.abort() : Promise.resolve()).then(() => repo.merge(receipt.incomingTip)).then(files => {
          if (!files.length)
            return root._finishConflict(key, repo, notify);
          return repo.replayResolutions(receipt).then(resolutions => repo.unmerged().then(unresolved => {
            const active = Object.assign({}, receipt, {baseTip: base, waiting: false, resolutions});
            return repo.writeConflict(active).then(() => root._setConflict(key, root._conflictStatus(active, unresolved)));
          }));
        });
      });
    }, false, false, notify);
  }

  function _routesDraftConflict(key, tip) {
    return !!_draftAlerts[key] || (typeof tip === "string" && tip.startsWith("draft-"));
  }

  function _abortDraftConflict(key, tip) {
    const current = _draftAlerts[key];
    if (!current || current.incomingTip !== tip)
      throw new Error(root._tr("errors.not-conflicted"));
    root._setDraftConflict(key, null);
    return root.appliedDirectory(key);
  }
}
