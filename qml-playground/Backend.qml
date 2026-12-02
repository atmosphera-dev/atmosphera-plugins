import QtQuick
import Quickshell
import qs.Services.Plugins
import qs.Services.UI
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
  property var _events: ({})
  property var _paused: ({})
  property var _cleanup: ({})
  property bool _started: false
  property bool _registered: false
  property bool _stopping: false

  signal historyChanged(string pluginId)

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
      updated: event => root._enqueue(event)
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

  function _report(key, message) {
    ToastService.showError(_tr("panel.title"), key ? (Registry.getPluginManifest(key)?.name || key) + ": " + message : message);
  }

  function _shellSelection(key, path) {
    return new Promise((resolve, reject) => {
      const callback = result => {
        if (result?.ok)
          resolve();
        else
          reject(new Error(result?.error?.code || result?.error || root._tr("errors.selection")));
      };
      if (path)
        Service.setPluginWorkingCopy(key, path, root.pluginApi.pluginId, callback);
      else
        Service.clearPluginWorkingCopy(key, callback);
    });
  }

  function _publish(key, repo, hash, meta) {
    const old = _selection[key];
    return repo.revision(hash).then(path => root._shellSelection(key, path).then(() => {
      root._setSelection(key, path, meta);
      return repo.retain([path, old]).then(() => path, error => {
        root._report(key, error.message);
        return path;
      });
    }, error => repo.removeWorktree(path).then(() => { throw error; }, cleanup => {
      root._report(key, cleanup.message);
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

  function _operation(key, action, internal, readOnly) {
    if (_stopping || (!ready && !internal) || !_eligible(key) || busyPlugins[key]) {
      const error = _tr(busyPlugins[key] ? "errors.busy" : "errors.unavailable");
      return Promise.resolve({ok: false, error});
    }
    _busy(key, true);
    return Promise.resolve().then(() => action(root._repository.forPlugin(key))).then(value => ({ok: true, value}), error => {
      root._report(key, error.message);
      return {ok: false, error: error.message};
    }).then(result => {
      root._busy(key, false);
      if (!readOnly)
        root.historyChanged(key);
      Qt.callLater(root._drainAll);
      return result;
    });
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
    if (conflict(key))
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
      if (!Registry.isPluginEnabled(key))
        return;
      const select = root._serves(key, path) ? Promise.resolve() : root._shellSelection(key, path);
      return select.then(() => root._resumeFork(key, repo));
    });
  }

  function _resumeFork(key, repo) {
    return repo.mergeHead().then(head => {
      let meta = root._upstream[key];
      if (head && meta && !meta.merging) {
        meta = Object.assign({}, meta, {merging: meta.version, pending: meta.tip !== head});
        root._meta(key, meta);
      } else if (!head && meta?.merging) {
        meta = Object.assign({}, meta, {merging: null});
        root._meta(key, meta);
      }
      const manifest = Registry.getPluginManifest(key);
      if (meta && manifest.version !== meta.version)
        root._enqueue({pluginId: key, newVersion: manifest.version, installedDir: Registry.getInstalledPluginDir(key)});
      const refresh = head && meta?.merging
        ? repo.unmerged().then(files => root._setConflict(key, {files, upstreamVersion: meta.merging}))
        : Promise.resolve();
      return refresh.then(() => root._resumeUpdate(key, repo)).catch(error => {
        root._setFlag("_paused", key, true);
        throw error;
      });
    });
  }

  function _serves(key, path) {
    const copy = Registry.workingCopySelection(key);
    return copy?.owner === pluginApi.pluginId && copy.dir === path;
  }

  function _enqueue(event) {
    const key = event.pluginId;
    const queue = _events[key] || (_events[key] = []);
    queue.push(event);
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
      if (root._events[key]?.length && !root._paused[key] && !root.busyPlugins[key] && root.ready
          && !root._stopping && root.isForked(key) && !root.cleanupPending(key) && root._eligible(key))
        root.retryUpdate(key);
    }
  }

  function retryUpdate(key) {
    return _operation(key, repo => {
      root._activeFork(key);
      const queue = root._events[key];
      const capture = queue?.length ? root._importUpdate(key, repo, queue[0]).then(() => {
        // The Git receipt settles capture even if the shell rejects publication.
        queue.shift();
        if (!queue.length)
          delete root._events[key];
      }) : Promise.resolve();
      return capture.then(() => root._resumeUpdate(key, repo)).then(path => {
        root._setFlag("_paused", key, false);
        return path;
      }, error => {
        root._setFlag("_paused", key, true);
        throw error;
      });
    });
  }

  function _setConflict(key, value) {
    const next = Object.assign({}, _alerts);
    if (value)
      next[key] = value;
    else
      delete next[key];
    _alerts = next;
  }

  function _importUpdate(key, repo, event) {
    const meta = _upstream[key];
    if (!meta || meta.version === event.newVersion)
      return;
    return repo.upstream(event.installedDir, event.newVersion, meta.tip).then(tip => {
      const next = Object.assign({}, meta, {tip, version: event.newVersion, pending: true});
      root._meta(key, next);
    });
  }

  function _publishHead(key, repo) {
    // A committed edit or merge is pending whenever the selected worktree is
    // not on the durable branch tip. Only _publish's shell receipt changes it.
    return repo.head().then(hash => {
      const path = root._selection[key];
      return path?.endsWith("-" + hash.slice(0, 12)) && root._serves(key, path)
        ? path : root._publish(key, repo, hash);
    });
  }

  function _resumeUpdate(key, repo) {
    return root._publishHead(key, repo).then(() => root._mergePending(key, repo))
      .then(() => root._selection[key]);
  }

  function _mergePending(key, repo) {
    const meta = _upstream[key];
    if (!meta?.pending || meta.merging)
      return Promise.resolve();
    return repo.merge(meta.tip).then(files => {
      root._meta(key, Object.assign({}, meta, {pending: false, merging: files.length ? meta.version : null}));
      if (!files.length)
        return root._publishHead(key, repo);
      root._setConflict(key, {files, upstreamVersion: meta.version});
      ToastService.showWarning(root._tr("panel.title"), root._tr("panel.conflict-toast", {
        plugin: Registry.getPluginManifest(key)?.name || key, version: meta.version
      }));
    });
  }

  function forkablePlugins() {
    if (!supported)
      return [];
    return Registry.getAllInstalledPluginIds().filter(key => root._eligible(key)
      && (root.isForked(key) || Registry.isPluginEnabled(key))).map(key => {
      const manifest = Registry.getPluginManifest(key);
      return {pluginId: key, name: manifest.name || manifest.id, version: manifest.version,
        source: Registry.getSourceNameByUrl(Registry.getPluginSourceUrl(key)) || ""};
    }).sort((a, b) => a.name.localeCompare(b.name));
  }

  function isForked(key) { return !!_selection[key]; }
  function cleanupPending(key) { return !!_cleanup[key]; }
  function updatePaused(key) { return !!_paused[key]; }
  function conflict(key) { return _alerts[key] || null; }

  function fork(key) {
    return _operation(key, repo => {
      if (root.isForked(key) || Registry.pluginWorkingCopy(key))
        throw new Error(root._tr("errors.already-forked"));
      if (!Registry.isPluginEnabled(key))
        throw new Error(root._tr("errors.unavailable"));
      const version = Registry.getPluginManifest(key).version;
      return repo.create(Registry.getInstalledPluginDir(key), version).then(hash =>
        root._publish(key, repo, hash, {tip: hash, version, merging: null, pending: false}).then(path => {
          const manifest = Registry.getPluginManifest(key);
          if (manifest.version !== version)
            root._enqueue({pluginId: key, newVersion: manifest.version, installedDir: Registry.getInstalledPluginDir(key)});
          return path;
        })).catch(error => {
        if (Registry.pluginWorkingCopy(key).startsWith(repo.revisions + "/"))
          throw error;
        return repo.drop().then(() => { throw error; }, cleanup => {
          root._report(key, cleanup.message);
          throw error;
        });
      });
    });
  }

  function files(key) { return _operation(key, repo => { root._activeFork(key); return repo.files(); }, false, true); }
  function readFile(key, rel) { return _operation(key, repo => { root._activeFork(key); return repo.read(rel); }, false, true); }
  function history(key) { return _operation(key, repo => { root._activeFork(key); return repo.history(); }, false, true); }

  function saveFile(key, rel, text) {
    return _operation(key, repo => {
      root._editable(key);
      return root._publishHead(key, repo).then(() => repo.save(rel, text)).then(() => root._publishHead(key, repo));
    });
  }

  function revertTo(key, commit) {
    return _operation(key, repo => {
      root._editable(key);
      if (!/^[0-9a-f]{40}$/.test(commit))
        throw new Error(root._tr("errors.invalid-revision"));
      return root._publishHead(key, repo).then(() => repo.revert(commit)).then(() => root._publishHead(key, repo));
    });
  }

  function unfork(key) {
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
    });
  }

  function resolveFile(key, rel, text) {
    return _operation(key, repo => {
      root._activeFork(key);
      const current = root.conflict(key);
      if (!current?.files.includes(rel))
        throw new Error(root._tr("errors.not-conflicted"));
      return repo.resolve(rel, text).then(files => {
        root._setConflict(key, {files, upstreamVersion: current.upstreamVersion});
        return files;
      });
    });
  }

  function completeMerge(key) {
    return _operation(key, repo => {
      root._activeFork(key);
      const current = root.conflict(key);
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
    });
  }

  function abortMerge(key) {
    return _operation(key, repo => {
      root._activeFork(key);
      if (!root.conflict(key))
        throw new Error(root._tr("errors.not-conflicted"));
      return repo.abort().then(() => {
        root._meta(key, Object.assign({}, root._upstream[key], {merging: null}));
        root._setConflict(key, null);
        return root._resumeUpdate(key, repo);
      });
    });
  }
}
