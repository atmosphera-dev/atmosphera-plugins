import QtQuick
import Quickshell
import qs.Commons
import qs.Services
import qs.Services.Plugins
import qs.Services.UI
import qs.Widgets

ShellRoot {
  id: root

  readonly property string phase: Quickshell.env("PLAYGROUND_PHASE")
  readonly property string source: Quickshell.env("PLAYGROUND_CATALOG")
  readonly property string owner: Registry.generateCompositeKey("qml-playground", source)
  readonly property string clean: Registry.generateCompositeKey("playground-clean", source)
  readonly property string collide: Registry.generateCompositeKey("playground-conflict", source)
  readonly property string other: Registry.generateCompositeKey("playground-other", source)
  property var toasts: []
  property var waiting: []

  SettingsBootstrap {}

  Window {
    id: surface
    width: 840
    height: 640
    visible: true
    title: "QML Playground integration fixture"
    NPluginSettingsPopup { id: popup; parent: surface.contentItem }
    Loader { id: panel; anchors.fill: parent; active: false }
  }

  Connections {
    target: ToastService
    function onNotify(title, description, icon, type, duration, actionLabel, actionCallback) {
      root.toasts.push({title, description, type});
    }
  }

  Component.onCompleted: {
    Version.currentVersion = Quickshell.env("PLAYGROUND_SHELL_VERSION");
    Version.versionKnown = true;
    Service.pluginContainer = surface.contentItem;
    waitFor(() => {
      const engine = backend();
      if (engine && !engine.supported)
        throw new Error("Shell lacks owner-aware working-copy completion");
      return Settings.isLoaded && engine?.ready && main(clean) && main(collide) && main(other);
    }, "initial shell load").then(() => {
      if (phase === "prepare")
        return prepare();
      if (phase === "exercise")
        return exercise();
      if (phase === "remove")
        return removeOwner();
      throw new Error("Unknown phase " + phase);
    }).then(() => Qt.exit(0), error => {
      console.error("PLAYGROUND_FAIL: " + error.message);
      Qt.exit(2);
    });
  }

  Timer {
    interval: 35
    running: true
    repeat: true
    onTriggered: {
      const jobs = root.waiting;
      root.waiting = [];
      for (const job of jobs) {
        try {
          if (job.condition())
            job.resolve();
          else if (Date.now() > job.until)
            job.reject(new Error("Timed out: " + job.message));
          else
            root.waiting.push(job);
        } catch (error) {
          job.reject(error);
        }
      }
    }
  }

  function check(condition, message) { if (!condition) throw new Error(message); }
  function pass(number) { console.log("PLAYGROUND_PASS: " + number); }
  function waitFor(condition, message) {
    return new Promise((resolve, reject) => waiting.push({condition, message, resolve, reject, until: Date.now() + 10000}));
  }
  function main(key) { return Service.getPluginAPI(key)?.mainInstance; }
  function backend() { return main(owner)?.backend; }
  function dir(key) { return main(key)?.pluginApi.pluginDir; }
  function value(key) { return main(key)?.value; }
  function upstream(key) { return main(key)?.upstream; }
  function installed(key, version) { return Registry.getPluginManifest(key)?.version === version; }
  function revision(number, path) {
    return new RegExp("/rev/[^/]+/" + number + "-[0-9a-f]{12}$").test(path || "");
  }
  function qml(text) { return "import QtQuick\nQtObject { readonly property string label: " + JSON.stringify(text) + " }\n"; }
  function result(promise) {
    return promise.then(receipt => {
      check(receipt.ok, receipt.error || "Backend operation failed");
      return receipt.value;
    });
  }
  function update(key) {
    return waitFor(() => Service.findAvailablePlugin(key), "catalog update entry").then(() =>
      new Promise((resolve, reject) => {
        Service.updatePlugin(key, (ok, error) => ok ? resolve() : reject(new Error(error || "Update refused")));
      }));
  }
  function uninstall() {
    return new Promise(resolve => Service.uninstallPlugin(owner, (ok, error) => resolve({ok, error})));
  }

  function prepare() {
    const engine = backend();
    const oldClean = main(clean);
    const oldCollide = main(collide);
    const oldOther = main(other);
    let first = "";
    const eligible = engine.forkablePlugins().map(row => row.pluginId).sort();
    check(JSON.stringify(eligible) === JSON.stringify([clean, collide, other].sort()), "wrong catalog eligibility");
    panel.setSource(Registry.pluginFileUrl(owner, "Panel.qml"), {pluginApi: oldApi()});
    panel.active = true;
    return waitFor(() => panel.status === Loader.Ready, "playground panel entry point").then(() => result(engine.fork(clean)))
      .then(path => {
        check(revision(1, path) && dir(clean) === path && value(clean) === "shipped" && main(clean) !== oldClean,
          "fork did not serve revision 1");
        check(main(collide) === oldCollide && main(other) === oldOther && !Registry.pluginWorkingCopy(other), "fork changed another plugin");
        return result(engine.history(clean));
      }).then(history => {
        check(history.length === 1 && history[0].upstream[0] === "1.0.0", "fork history lacks shipped tag");
        first = history[0].commit;
        pass(1);
        return result(engine.files(clean));
      }).then(files => {
        check(files.includes("Value.qml"), "editable sibling missing from file list");
        return result(engine.readFile(clean, "Value.qml"));
      }).then(text => {
        check(text === qml("shipped"), "editable tree differs from installed tree");
        return result(engine.saveFile(clean, "Value.qml", qml("kid")));
      }).then(path => {
        check(revision(2, path) && dir(clean) === path && value(clean) === "kid", "live sibling change not served from revision 2");
        pass(2);
        return result(engine.history(clean));
      }).then(history => {
        check(history.length === 2 && history[1].commit === first, "history did not retain initial commit");
        return result(engine.revertTo(clean, first));
      }).then(path => {
        check(revision(3, path) && dir(clean) === path && value(clean) === "shipped", "revert did not serve original content at a fresh URL");
        return result(engine.history(clean));
      }).then(history => {
        check(history.length === 3 && history[0].subject.startsWith("Restore ") && history[2].commit === first, "revert rewrote history");
        pass(3);
        return result(engine.saveFile(clean, "Value.qml", qml("kid")));
      }).then(path => {
        check(revision(4, path) && dir(clean) === path && value(clean) === "kid", "no saved revision to restore across restart");
      });
  }

  function oldApi() { return Service.getPluginAPI(owner); }

  function exercise() {
    check(revision(4, dir(clean)) && value(clean) === "kid", "restart did not reapply selection");
    pass(4);
    let path = dir(clean);
    Service.disablePlugin(owner);
    return waitFor(() => !main(owner) && !Registry.pluginWorkingCopy(clean) && value(clean) === "shipped", "disable clears working copy")
      .then(() => {
        check(dir(clean) === Registry.getInstalledPluginDir(clean) && installed(clean, "1.0.0"), "disable did not select installed copy");
        pass(5);
        Service.enablePlugin(owner, true);
        return waitFor(() => backend()?.ready && dir(clean) === path && value(clean) === "kid", "reenable restores the fork");
      }).then(() => update(clean))
      .then(() => waitFor(() => installed(clean, "1.1.0") && dir(clean) !== path && upstream(clean) === "new"
        && !backend().busyPlugins[clean], "clean merge runtime"))
      .then(() => {
        check(value(clean) === "kid" && revision(5, dir(clean)), "clean update lost the edited sibling");
        return result(backend().history(clean));
      }).then(history => {
        check(history[0].subject.startsWith("Merge ") && history.some(row => row.upstream.includes("1.1.0")), "clean update did not create a merge and upstream tag");
        pass(6);
        return result(backend().fork(collide));
      }).then(() => result(backend().saveFile(collide, "Value.qml", qml("kid conflict"))))
      .then(saved => {
        path = saved;
        return update(collide);
      }).then(() => waitFor(() => backend().conflict(collide) && !backend().busyPlugins[collide], "overlapping update conflict"))
      .then(() => {
        const conflict = backend().conflict(collide);
        check(installed(collide, "1.1.0") && dir(collide) === path && value(collide) === "kid conflict", "conflict replaced live fork");
        check(conflict.upstreamVersion === "1.1.0" && conflict.files.includes("Value.qml"), "conflict files or version missing");
        check(toasts.some(toast => toast.type === "warning" && toast.title === "QML Playground" && toast.description.includes("conflicts with your fork")), "conflict did not post a toast");
        return result(backend().resolveFile(collide, "Value.qml", qml("resolved")));
      }).then(files => {
        check(files.length === 0, "resolveFile did not stage the resolution");
        return result(backend().completeMerge(collide));
      }).then(saved => {
        check(revision(3, saved) && dir(collide) === saved && value(collide) === "resolved" && !backend().conflict(collide), "resolved merge not served");
        pass(7);
        return result(backend().unfork(clean));
      }).then(() => {
        check(!Registry.pluginWorkingCopy(clean) && dir(clean) === Registry.getInstalledPluginDir(clean) && upstream(clean) === "new" && value(clean) === "shipped", "unfork did not serve the installed update");
        pass(8);
        return keepEditing();
      }).then(() => busyTarget());
  }

  function keepEditing() {
    const live = main(collide);
    const data = oldApi().dataDir;
    check(popup.openPluginSettings(Registry.getPluginManifest(collide), "settings"), "could not open real target Settings");
    return waitFor(() => popup.visible && popup.loadedPage(), "target Settings page").then(() => {
      popup.loadedPage().edit();
      check(popup.dirty, "fixture did not create pending settings input");
      const removal = uninstall();
      return waitFor(() => popup.discardPending, "removal prompts to discard target Settings").then(() => {
        popup.keepEditing();
        return removal;
      });
    }).then(receipt => {
      check(receipt.ok === false && oldApi()?.dataDir === data && main(collide) === live && popup.dirty && popup.visible && value(collide) === "resolved",
        "Keep Editing did not cancel owner removal and retain target editing");
      pass(11);
      popup.requestClose();
      popup.confirmDiscard();
      return waitFor(() => !popup.visible && Service.canPresentPlugin(collide), "close dirty fixture Settings");
    });
  }

  function busyTarget() {
    const live = main(collide);
    let held = false;
    const release = Service.registerPluginPresentation(collide, () => { held = true; });
    check(release, "could not hold target retirement");
    const inFlight = new Promise(resolve => Service.clearPluginWorkingCopy(collide, resolve));
    return waitFor(() => held && !Service.canPresentPlugin(collide), "busy target replacement").then(() => uninstall())
      .then(receipt => {
        check(receipt.ok === false && main(owner) && main(collide) === live && value(collide) === "resolved", "busy target did not cancel owner removal");
        Service.cancelPluginRetirement(collide);
        release();
        return inFlight;
      }).then(receipt => {
        check(!receipt.ok && Registry.pluginWorkingCopy(collide), "cancelled target clear changed selection");
        pass(12);
      });
  }

  function removeOwner() {
    check(value(collide) === "resolved" && Registry.pluginWorkingCopy(collide), "no active fork before owner removal");
    return uninstall().then(receipt => {
      check(receipt.ok === true, "owner uninstall failed: " + receipt.error);
      check(!main(owner), "owner uninstall left its main instance loaded");
      check(!Registry.pluginWorkingCopy(collide), "owner uninstall left the target working copy selected");
      check(value(collide) === "shipped conflict" && dir(collide) === Registry.getInstalledPluginDir(collide),
        "owner removed before installed target was serving: " + value(collide) + " at " + dir(collide));
      pass(9);
    });
  }
}
