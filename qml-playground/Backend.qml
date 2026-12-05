import QtQuick
import Quickshell
import qs.Services.Plugins
import "Repository.js" as Repository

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
  property var _alerts: ({})
  property var _draftAlerts: ({})
  property int _draftConflictSequence: 0
  property var _events: ({})
  property var _paused: ({})
  property var _cleanup: ({})
  property var _draftBuffers: new Map()
  property var _operationQueue: new Map()
  property int _requestSequence: 0
  property bool _started: false
  property bool _registered: false
  property bool _replayComplete: false
  property bool _stopping: false

  signal historyChanged(string pluginId)
  signal draftChanged(string pluginId)
  signal draftReconciled(string pluginId, var files)

  Component {
    id: commandFactory
    Command {}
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
    _upstream = Object.assign({}, state._upstream);
    const selection = {};
    for (const key of Object.keys(state)) {
      if (Repository.slot(key) && root._validRevision(key, state[key]))
        selection[key] = state[key];
    }
    _selection = selection;
    _repository = Repository.open(_run, _fs, pluginApi.dataDir);
    _repository.init().then(() => Promise.all(Object.keys(selection).filter(_eligible).map(key =>
      root._operation(key, repo => root._restore(key, repo), true)))).then(() => {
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
    pluginApi.state = Object.assign({}, _selection, {_upstream});
    pluginApi.saveState();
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
    notify({kind: "error", title: _tr("panel.title"),
      description: key ? (Registry.getPluginManifest(key)?.name || key) + ": " + message : message});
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

  function _operation(key, action, internal, readOnly, notify, enqueue) {
    const request = {action, internal, readOnly, notify};
    if (busyPlugins[key]) {
      if (!enqueue || !ready || _stopping)
        return Promise.resolve({ok: false, error: _tr("errors.busy")});
      return new Promise(resolve => {
        const queue = root._operationQueue.get(key) || [];
        queue.push({request, resolve});
        root._operationQueue.set(key, queue);
      });
    }
    if (!_canRunOperation(key, request))
      return Promise.resolve({ok: false, error: _tr("errors.unavailable")});
    _busy(key, true);
    return _runOperation(key, request);
  }

  function _canRunOperation(key, request) {
    return !_stopping && (ready || request.internal) && _eligible(key);
  }

  function _runOperation(key, request) {
    const admitted = _canRunOperation(key, request);
    const receipt = admitted ? Promise.resolve().then(() => request.action(root._repository.forPlugin(key)))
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
      next.resolve(_runOperation(key, next.request));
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
    return Promise.all([repo.mergeHead(), repo.captureTip()]).then(([head, receipt]) => {
      const cached = root._upstream[key];
      if (head) {
        const merging = head === receipt.tip ? Promise.resolve(receipt) : repo.captureAt(head);
        return Promise.all([merging, repo.unmerged()]).then(([incoming, files]) => {
          root._meta(key, Object.assign({}, receipt, {merging: incoming.version, pending: head !== receipt.tip}));
          root._setConflict(key, {files, upstreamVersion: incoming.version});
        });
      }
      return repo.contains(receipt.tip).then(merged => {
        // A cache for this exact tip can remember an explicit Abort. A cache
        // for an older tip cannot veto recovery of the durable newer capture.
        const pending = !merged && (cached?.tip !== receipt.tip || cached.pending);
        const meta = Object.assign({}, receipt, {merging: null, pending});
        root._meta(key, meta);
      });
    }).then(() => root._resumeUpdate(key, repo)).catch(error => {
      root._setFlag("_paused", key, true);
      throw error;
    });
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

  function retryUpdate(key, notify) {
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
    return root._publishHead(key, repo, notify).then(() => root._mergePending(key, repo, notify))
      .then(() => root._selection[key]);
  }

  function _mergePending(key, repo, notify = root._backgroundFeedback) {
    const meta = _upstream[key];
    if (!meta?.pending || meta.merging)
      return Promise.resolve();
    return repo.merge(meta.tip).then(files => {
      root._meta(key, Object.assign({}, meta, {pending: false, merging: files.length ? meta.version : null}));
      if (!files.length)
        return root._publishHead(key, repo, notify);
      root._setConflict(key, {files, upstreamVersion: meta.version});
      notify({kind: "warning", title: root._tr("panel.title"), description: root._tr("panel.conflict-toast", {
        plugin: Registry.getPluginManifest(key)?.name || key, version: meta.version
      })});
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
      return ["barWidget", "panel", "desktopWidget", "controlCenterWidget"].some(role => entries[role]);
    }).map(row => Object.assign(row, {enabled: Registry.isPluginEnabled(row.pluginId)}));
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

  function _appliedDirectory(key) {
    return _selection[key] || Registry.getInstalledPluginDir(key);
  }

  function files(key) {
    return _operation(key, repo => Promise.all([
      root._recoverDraft(key, repo), root._fs(["list-files", root._appliedDirectory(key)])
    ]).then(([draft, result]) => {
      const paths = new Set(JSON.parse(result.text));
      for (const rel of Object.keys(draft?.changes || {})) {
        if (draft.changes[rel] === null)
          paths.delete(rel);
        else
          paths.add(rel);
      }
      return Array.from(paths).sort();
    }), false, true, undefined, true);
  }

  function openEditorFiles(key) {
    const entries = Registry.getPluginManifest(key)?.entryPoints || {};
    return files(key).then(result => result.ok ? {ok: true, value: result.value.map(path => ({path,
      roles: Object.keys(entries).filter(role => entries[role] === path)}))} : result);
  }

  function readFile(key, rel) {
    return _operation(key, repo => root._recoverDraft(key, repo).then(draft => {
      if (Object.prototype.hasOwnProperty.call(draft?.changes || {}, rel)) {
        if (draft.changes[rel] === null)
          throw new Error(root._tr("errors.unavailable"));
        return draft.changes[rel];
      }
      return root._fs(["read", root._appliedDirectory(key), rel]).then(result => JSON.parse(result.text));
    }), false, true, undefined, true);
  }

  function _mergeFile(key, rel) {
    _activeFork(key);
    const current = _gitConflict(key);
    if (!current?.files.includes(rel))
      throw new Error(_tr("errors.not-conflicted"));
    return current;
  }

  function readMergeFile(key, rel) {
    return _operation(key, repo => {
      root._mergeFile(key, rel);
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
      const provenance = mode === "delete" || mode === "new" ? repo.shippedPath(rel) : Promise.resolve(false);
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
    return _operation(key, repo => {
      if (root.cleanupPending(key) || typeof rel !== "string" || (mode !== "delete" && typeof content !== "string"))
        throw new Error(root._tr("errors.unavailable"));
      // Refuse deletion of a shipped install without creating a fork.
      const exists = repo.exists().then(forked => {
        if (!forked && mode === "delete")
          throw new Error("Only added files can be deleted");
        return root._ensureLocalFork(key, repo);
      });
      return exists.then(() => root._recoverDraft(key, repo))
        .then(draft => root._persistDraftEdit(key, repo, draft, rel, content, mode))
        .then(draft => root._reconcileDraftEdit(key, repo, draft));
    }, false, false, undefined, true);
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

  function recordDraft(key, rel, text) { return _changeDraft(key, rel, text, "edit"); }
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
      const changes = Object.assign(Object.create(null), draft.changes);
      const main = Registry.getPluginManifest(key)?.entryPoints?.main;
      if (typeof main === "string")
        delete changes[main];
      return repo.stageDraftGeneration(draft, changes).then(path => {
        let release;
        return {root: path, release: () => release || (release = repo.removeWorktree(path).catch(error => {
          release = undefined;
          throw error;
        }))};
      });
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
          return root._appliedDirectory(key);
        });
      });
  }

  function applyDraft(key, id, generation, notify) {
    return _operation(key, repo => root._draftGeneration(key, repo, id, generation)
      .then(draft => root._checkDraftBase(key, repo, draft)).then(({draft, receipt}) => repo.saveBatch(draft).then(hash => {
        if (!hash)
          return repo.recordDraft(null).then(() => {
            root.draftChanged(key);
            return root._appliedDirectory(key);
          });
        const meta = Object.assign({}, receipt, {pending: false, merging: null});
        return root._publish(key, repo, hash, meta, notify).then(path =>
          root._acceptDraft(key, repo, draft, hash).then(() => path));
      })), false, false, notify, true);
  }
  function setVersionName(key, commit, name, notify) {
    return _operation(key, repo => {
      root._activeFork(key);
      if (typeof name !== "string" || /[\r\n\u2028\u2029]/.test(name.trim()))
        throw new Error(root._tr("errors.invalid-version-name"));
      if (typeof commit !== "string" || !/^[0-9a-f]{40}$/.test(commit))
        throw new Error(root._tr("errors.invalid-revision"));
      return repo.setVersionName(commit, name.trim());
    }, false, false, notify);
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
    return _operation(key, repo => {
      root._activeFork(key);
      const selected = root._selection[key];
      return Promise.all([repo.history(), root._serves(key, selected) ? repo.revisionHash(selected) : ""])
        .then(([rows, applied]) => {
          const now = new Date();
          return rows.map(row => {
            const targets = row.restored ? rows.filter(candidate => candidate.commit.startsWith(row.restored)) : [];
            return Object.assign(row, {current: row.commit === applied,
              label: root.formatVersionLabel(row, now, targets.length === 1 ? targets[0] : null)});
          });
        });
    }, false, true, notify, true);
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
        root._setSelection(key, "", null);
        root._setFlag("_cleanup", key, false);
      });
    }, false, false, notify);
  }

  function conflictFile(key, rel, tip) {
    return _operation(key, repo => {
      const current = root._activeDraftConflict(key, rel, tip);
      return repo.inspectDraftConflict(current.draft, current.comparison, rel);
    }, false, true, () => {});
  }

  function resolveFile(key, rel, text, notify, tip) {
    return _operation(key, repo => {
      if (_draftAlerts[key] || typeof tip === "string" && tip.startsWith("draft-"))
        return root._resolveDraftConflict(key, repo, root._activeDraftConflict(key, rel, tip), rel, text);
      const current = root._mergeFile(key, rel);
      return repo.resolve(rel, text).then(files => {
        root._setConflict(key, {files, upstreamVersion: current.upstreamVersion});
        return files;
      });
    }, false, false, notify);
  }

  function completeMerge(key, notify, tip) {
    return _operation(key, repo => {
      if (_draftAlerts[key] || typeof tip === "string" && tip.startsWith("draft-"))
        return root._completeDraftConflict(key, repo, root._activeDraftConflict(key, undefined, tip));
      root._activeFork(key);
      const current = root._gitConflict(key);
      if (!current || current.files.length)
        throw new Error(root._tr("errors.unresolved"));
      return repo.complete().then(() => {
        root._meta(key, Object.assign({}, root._upstream[key], {merging: null}));
        root._setConflict(key, null);
        return root._resumeUpdate(key, repo).catch(error => {
          root._setFlag("_paused", key, true);
          throw error;
        });
      });
    }, false, false, notify);
  }

  function abortMerge(key, notify, tip) {
    return _operation(key, repo => {
      if (_draftAlerts[key] || typeof tip === "string" && tip.startsWith("draft-"))
        return root._abortDraftConflict(key, tip);
      root._activeFork(key);
      if (!root._gitConflict(key))
        throw new Error(root._tr("errors.not-conflicted"));
      return repo.abort().then(() => {
        root._meta(key, Object.assign({}, root._upstream[key], {merging: null}));
        root._setConflict(key, null);
        return root._resumeUpdate(key, repo);
      });
    }, false, false, notify);
  }

  function _abortDraftConflict(key, tip) {
    const current = _draftAlerts[key];
    if (!current || current.incomingTip !== tip)
      throw new Error(root._tr("errors.not-conflicted"));
    root._setDraftConflict(key, null);
    return root._appliedDirectory(key);
  }
}
