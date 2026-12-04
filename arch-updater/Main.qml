import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

Item {
  id: root

  // Plugin API (injected by PluginService)
  property var pluginApi: null

  // Configuration-dependent checks belong to one client per captured
  // runtime identity; Main owns their cache and lifetime.
  property var _settingsConsumers: new Map()
  Component {
    id: clientFactory
    ArchUpdaterSettingsClient {}
  }
  function settingsConsumerFor(context) {
    if (!context || !context.current())
      return null;
    if (_settingsConsumers.has(context))
      return _settingsConsumers.get(context);
    var client = clientFactory.createObject(root, {
                                              settingsContext: context,
                                              pluginApi: pluginApi,
                                              backgroundFeedback: request => {
                                                if (context.current()) root.pluginApi?.showToast?.(request);
                                              },
                                              admitUpdate: function (command, toast, notify, completion) {
                                                return root._admitUpdate(context, command, toast, notify, completion);
                                              },
                                              retire: function (retired) {
                                                root._settingsConsumers.delete(context);
                                                retired.destroy();
                                              }
                                            });
    _settingsConsumers.set(context, client);
    return client;
  }
  // Existing plugin-level entry points remain explicitly plugin-scoped.
  readonly property var settingsConsumer: pluginApi ? settingsConsumerFor(pluginApi.settingsContext) : null
  readonly property string systemStr: settingsConsumer?.systemStr ?? ""
  readonly property string aurStr: settingsConsumer?.aurStr ?? ""
  readonly property string flatpakStr: settingsConsumer?.flatpakStr ?? ""
  readonly property var updates: settingsConsumer?.updates ?? []
  readonly property bool refreshing: settingsConsumer?.refreshing ?? false
  readonly property bool noctaliaUpdate: settingsConsumer?.noctaliaUpdate ?? false

  // Serialize package lookups. A query owns both its command and completion,
  // so submitting another query cannot replace the recipient of stdout.
  Process {
    id: checkRepo

    property var _pending: []
    property var _active: null
    stdout: StdioCollector { id: repoOutput }

    function finishQuery(output) {
      const query = _active;
      _active = null;
      Qt.callLater(startNextQuery);
      query?.completed(output);
    }

    function startNextQuery() {
      if (_active || _pending.length === 0)
        return;
      _active = _pending.shift();
      command = _active.command;
      running = true;
    }

    function runQuery(cmd, completed) {
      _pending.push({ command: cmd, completed });
      Qt.callLater(startNextQuery);
    }

    onExited: finishQuery(repoOutput.text)
    // FailedToStart has no exited signal.
    onRunningChanged: if (!running && _active) finishQuery("")
  }

  // Process to return the Homepage for a package
  // Same as checkRepo but kept seperate incase one ends up needing to be different
  Process {
    id: getHomepage

    property string _output: ""
    property var _callback: null

    stdout: SplitParser {
      onRead: data => getHomepage._output += data + "\n"
    }

    onExited: {
      if (_callback)
        _callback(_output);
      _output = "";
      _callback = null;
    }

    function run(cmd, callback) {
      _output = "";
      _callback = callback;
      command = cmd;
      running = true;
    }
  }

  function openURL(source, id, notify) {
    // Opens the page for the package
    // AUR and Flatpaks have the same URL for all packages but pacman can have multiple repos from which it sources
    // So it also checks the repo from which a package originates to open the correct URL
    var url = "";
    switch (source) {
    case "system":
      checkRepo.runQuery(["sh", "-c", "LC_ALL=C pacman -Si " + id + " 2>/dev/null | awk '/^Repository/  {print $3; exit}'"], output => {
        var repo = output.trim();
        switch (repo) {
        case "cachyos-znver4":
          url = "https://packages.cachyos.org/package/cachyos-znver4/x86_64_v4/" + id;
          break;
        case "cachyos-extra-znver4":
          url = "https://packages.cachyos.org/package/cachyos-extra-znver4/x86_64_v4/" + id;
          break;
        case "cachyos-core-znver4":
          url = "https://packages.cachyos.org/package/cachyos-core-znver4/x86_64_v4/" + id;
          break;
        case "extra":
          url = "https://archlinux.org/packages/extra/x86_64/" + id;
          break;
        case "multilib":
          url = "https://archlinux.org/packages/multilib/x86_64/" + id;
          break;
        case "core":
          url = "https://archlinux.org/packages/core/x86_64/" + id;
          break;
        default:
          Logger.w("Arch Updater", "Failed to match repo: " + repo);
          notify?.({ kind: "error", title: "Failed to match repo: " + repo });
          url = "";
          break;
        }
        Logger.i("Arch Updater", "Opening URL: " + url);
        Qt.openUrlExternally(url);
      });
      break;
    case "aur":
      url = "https://aur.archlinux.org/packages/" + id;
      Logger.i("Arch Updater", "Opening URL: " + url);
      Qt.openUrlExternally(url);
      break;
    case "flatpak":
      url = "https://flathub.org/en/apps/" + id;
      Logger.i("Arch Updater", "Opening URL: " + url);
      Qt.openUrlExternally(url);
      break;
    default:
      Logger.w("Arch Updater", "Unkown source: " + source);
      notify?.({ kind: "error", title: "Unable to open URL\nUnkown source: " + source });
      break;
    }
  }

  function copy(text, origin, originApi) {
    // Copy the text and send a toast
    Quickshell.execDetached(["sh", "-c", "wl-copy '" + text + "'"]);
    originApi?.showToast?.(origin, { kind: "notice", title: 'Copied "' + text + '"' });
    Logger.d("Arch Updater", "Copied " + text);
  }

  function openHomepage(source, id) {
    if (settingsConsumer)
      settingsConsumer.openHomepage(source, id);
  }

  function refresh() {
    if (settingsConsumer)
      settingsConsumer.refresh();
  }

  function update() {
    return settingsConsumer?.update() ?? false;
  }

  // Package updates affect one machine. After admission, neither a query
  // generation nor the originating settings client owns this Process.
  property var _admittedUpdate: null
  readonly property bool updating: _admittedUpdate !== null
  function _admitUpdate(context, command, toast, notify, completion) {
    if (!context.current() || !command)
      return false;
    if (updating) {
      if (toast)
        notify?.({ kind: "notice", title: "An update command is already running" });
      return false;
    }
    _admittedUpdate = { context, notify: toast ? completion?.() : null };
    Logger.i("Arch Updater", "Updating...");
    runUpdate.command = ["sh", "-c", command];
    runUpdate.running = true;
    return true;
  }

  function _finishUpdate(message, success, refreshOrigin) {
    var admission = _admittedUpdate;
    if (!admission)
      return;
    _admittedUpdate = null;
    if (success) {
      Logger.i("Arch Updater", message);
      admission.notify?.({ kind: "notice", title: message });
    } else {
      Logger.w("Arch Updater", message);
      admission.notify?.({ kind: "error", title: message });
    }
    if (refreshOrigin && admission.context.current())
      _settingsConsumers.get(admission.context)?.refreshAfterUpdate();
  }

  Process {
    id: runUpdate
    onExited: function (code, status) {
      var message = "Update command exited with status " + code;
      if (status !== 0)
        message += " (abnormal exit)";
      root._finishUpdate(message, code === 0 && status === 0, true);
    }
    // Quickshell's FailedToStart clears running without emitting exited.
    onRunningChanged: if (!running) root._finishUpdate("Update command failed to start", false, false)
  }

  Component.onDestruction: if (updating) Logger.w("Arch Updater", "Update command cancelled because the plugin is unloading")

  IpcHandler {
    target: "plugin:arch-updater"

    function refresh() {
      Logger.d("Arch Updater", "Refreshing through IPC...");
      root.refresh();
    }

    function update() {
      Logger.d("Arch Updater", "Updating through IPC...");
      root.update();
    }
  }
}
