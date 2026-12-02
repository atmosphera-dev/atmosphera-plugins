import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Services.Plugins
import qs.Services.UI

ShellRoot {
  SettingsBootstrap {
    id: bootstrap
  }
  Loader {
    active: bootstrap.ready
    sourceComponent: Component {
      Item {
        id: root
        property var api: null
        property var main: null
        property var colorConsumer: null
        property var baselineConsumer: null
        property var producer: null
        property int attempts: 0
        property int saves: 0
        property var frameReplies: []
        property string firstFrame: ""
        property var held: null
        property var lastReceipt: null
        property var effects: []
        property string phase: "owner"
        property bool started: false
        readonly property string pluginId: "video-wallpaper"
        readonly property string mode: Quickshell.env("WALLPAPER_REVIEW_CASE")
        readonly property string work: Quickshell.env("WALLPAPER_REVIEW_WORK")
        readonly property string first: Quickshell.env("WALLPAPER_REVIEW_FIRST")
        readonly property string outside: Quickshell.env("WALLPAPER_REVIEW_OUTSIDE")
        readonly property string original: Quickshell.env("WALLPAPER_REVIEW_ORIGINAL")
        readonly property string name: Quickshell.screens[0].name
        function check(ok, label) {
          if (!ok)
            throw new Error("WALLPAPER_GENERATION_ASSERT: " + phase + " " + label);
        }
        function fail(error) {
          console.error(String(error));
          Qt.exit(2);
        }
        function find(item, type, seen) {
          if (!item || seen.indexOf(item) !== -1)
            return null;
          seen.push(item);
          if (String(item).indexOf(type + "_QMLTYPE") === 0)
            return item;
          for (var key of ["children", "resources", "instances"]) {
            if (!(key in item))
              continue;
            for (var child of item[key] || []) {
              var found = find(child, type, seen);
              if (found)
                return found;
            }
          }
          return null;
        }
        function command(argv, next) {
          phase = next;
          operation.command = argv;
          operation.running = true;
        }
        function select(path) {
          var monitors = Settings.store.copyValue(api.pluginSettings.monitors);
          monitors[name].currentWallpaper = path;
          api.pluginSettings.monitors = monitors;
        }
        function holdFrame(source, path, ready, release) {
          try {
            check(ready && path !== "", "real provider exported a frame before delivery");
            frameReplies.push({ source: source, path: path, release: release });
          } catch (error) {
            fail(error);
          }
        }
        function pass() {
          observed.setText(JSON.stringify({
                                            wallpaper: WallpaperService.getWallpaper(name),
                                            effects: effects,
                                            saves: saves,
                                            firstFrame: firstFrame
                                          }));
          console.log("WALLPAPER_GENERATION: PASS " + mode);
          Qt.exit(0);
        }
        function begin() {
          var manifest = Registry.getPluginManifest(pluginId);
          if (started || !Settings.isLoaded || !manifest)
            return;
          started = true;
          Service._openSettingsOwner(pluginId, function (owner) {
            try {
              check(owner && owner.status === "Ready", "real native preference owner");
              api = Service.createPluginAPI(pluginId, manifest, owner, {}, {}, {});
              var save = api.saveSettings;
              api.saveSettings = function (callback) {
                saves++;
                return save(function (receipt) {
                  lastReceipt = receipt;
                  if (mode === "baseline-obsolete")
                    held = function () {
                      callback(receipt);
                    };
                  else if (typeof callback === "function")
                    callback(receipt);
                });
              };
              var loaded = Object.assign({}, Service.loadedPlugins);
              loaded[pluginId] = {
                api: api
              };
              Service.loadedPlugins = loaded;
              WallpaperService.init();
              phase = "service";
            } catch (error) {
              fail(error);
            }
          });
        }
        function drive() {
          if (phase === "owner")
            begin();
          if (phase === "service" && WallpaperService.isInitialized) {
            var component = Qt.createComponent(Registry.pluginFileUrl(pluginId, api.manifest.entryPoints.main));
            check(component.status === Component.Ready, component.errorString());
            main = component.createObject(root, {
                                            pluginApi: api
                                          });
            check(main !== null, "actual Main constructed");
            colorConsumer = find(main, "ColorGeneration", []);
            baselineConsumer = find(main, "InnerService", []);
            producer = find(main, "Thumbnails", []);
            check(colorConsumer && baselineConsumer && producer, "actual producer and per-screen consumers");
            if (mode === "replacement" || mode === "disable")
              producer.reviewGate = holdFrame;
            phase = "generation";
          }
          if (phase === "generation") {
            if (mode === "init-retry") {
              if (!main.thumbnailGenerationFailed)
                return;
              check(producer.failureFor(first).code === "retention-unavailable", "failure reached real frame retention");
              check(!main.thumbCacheReady && saves === 0 && WallpaperService.getWallpaper(name) === original, "blocked frame store cannot publish readiness, preferences, or colors");
              command(["rm", "--", Quickshell.env("WALLPAPER_REVIEW_FRAME_DIR")], "init-repaired");
              return;
            }
            if (mode === "refresh-membership" && main.thumbCacheReady && main.getThumbPath(first) !== "" && WallpaperService.getWallpaper(name) === main.getThumbPath(first)) {
              firstFrame = main.getThumbPath(first);
              check(producer.folderModel.indexOf(first) !== -1, "initial selection belongs to the browsed folder");
              // Keep a valid selection during Refresh. Exporting selected media
              // and listing the browsed directory are independent contracts.
              select(outside);
              command(["sh", "-c", "cp -- \"$1\" \"$2\" && rm -- \"$3\"", "refresh-media", work + "/added.mp4", work + "/media/added.mp4", first], "membership-changed");
              return;
            }
            if (mode === "failure" || mode === "retry") {
              if (!main.thumbnailGenerationFailed)
                return;
              check(!main.thumbCacheReady, "failed real decode never publishes readiness");
              phase = "settle-failure";
              settle.start();
              return;
            }
            if ((mode === "replacement" || mode === "disable") && frameReplies.length === 1) {
              check(frameReplies[0].source === first && !main.thumbCacheReady, "real first frame reply is held before plugin readiness");
              firstFrame = frameReplies[0].path;
              if (mode === "replacement") {
                phase = "replacement";
                select(outside);
              } else {
                phase = "disabling";
                api.pluginSettings.enabled = false;
              }
              return;
            }
            if (mode.indexOf("baseline-") === 0 && main.thumbCacheReady) {
              check(saves === 0 && WallpaperService.getWallpaper(name) === original, "startup is not a preference action or color effect while disabled");
              if (mode === "baseline-retry")
                command(["chmod", "555", Settings.configDir + "settings/plugins"], "baseline-denied");
              else {
                firstFrame = main.getThumbPath(first);
                check(firstFrame !== "", "first selected frame is known before replacing baseline");
                phase = "baseline-held";
                api.pluginSettings.enabled = true;
              }
              return;
            }
            if (mode === "outside" && main.getThumbPath(outside) !== "" && WallpaperService.getWallpaper(name) === main.getThumbPath(outside)) {
              check(saves === 0, "outside-folder selection has one shared producer and no startup save");
              pass();
            }
          }
          if (phase === "replacement" && frameReplies.length === 2) {
            check(frameReplies[1].source === outside && frameReplies[1].path !== firstFrame, "real replacement frame reply is independently held");
            check(!main.thumbCacheReady, "obsolete generation cannot acknowledge the replacement");
            frameReplies[0].release();
            check(!main.thumbCacheReady && producer.thumbnailFor(first) === "" && effects.indexOf(firstFrame) === -1, "late first reply cannot restore an obsolete thumbnail or apply colors");
            phase = "replacement-released";
            frameReplies[1].release();
            return;
          }
          if (phase === "disabling" && !colorConsumer.wallpaperEnabled) {
            phase = "disabled";
            frameReplies[0].release();
            return;
          }
          if (phase === "disabled" && main.thumbCacheReady) {
            phase = "settle-disabled";
            settle.start();
            return;
          }
          if (phase === "baseline-failed") {
            check(WallpaperService.getWallpaper(name) === original, "unacknowledged baseline cannot apply colors");
            if (lastReceipt?.status !== "failed")
              return;
            check(!baselineConsumer.baselineReady && WallpaperService.getWallpaper(name) === original, "failed baseline blocks the color effect");
            command(["chmod", "755", Settings.configDir + "settings/plugins"], "baseline-repaired");
            return;
          }
          if (phase === "baseline-held" && held) {
            check(WallpaperService.getWallpaper(name) === original && !baselineConsumer.baselineReady, "real saved baseline receipt is held before acknowledgement");
            select(outside);
            var release = held;
            held = null;
            phase = "baseline-replacement-pending";
            release();
            return;
          }
          if (phase === "baseline-replacement-pending") {
            check(WallpaperService.getWallpaper(name) === original, "replacement baseline still waits for its own receipt");
            if (held) {
              phase = "settle-baseline";
              settle.start();
            }
            return;
          }
          if (phase === "refresh-generating") {
            check(!main.thumbnailGenerationFailed, "Refresh can still export the current selection");
            if (!main.thumbCacheReady)
              return;
            var added = work + "/media/added.mp4";
            check(producer.folderModel.indexOf(added) !== -1 && producer.folderModel.indexOf(first) === -1, "Refresh observes added and removed real media");
            select(added);
            phase = "refresh-selected";
          }
          var selected = phase === "refresh-selected" ? work + "/media/added.mp4" : phase === "replacement-released" || phase === "baseline-replaced" ? outside : first;
          if (["retrying", "replacement-released", "baseline-retrying", "baseline-replaced", "init-retrying", "refresh-selected"].indexOf(phase) !== -1 && main.getThumbPath(selected) !== "" && WallpaperService.getWallpaper(name) === main.getThumbPath(selected)) {
            check(!colorConsumer.generationFailed && main.thumbCacheReady, "consumer sees repaired current generation");
            if (phase === "refresh-selected") {
              check(main.getThumbPath(selected) !== "", "newly selected media has a public thumbnail");
              check(producer.thumbnailFor(first) === "" && main.getThumbPath(first) === "", "deleted selection no longer has a thumbnail entry");
            }
            if (phase === "baseline-replaced" || phase === "replacement-released")
              check(producer.thumbnailFor(first) === "" && effects.indexOf(firstFrame) === -1, "obsolete receipt cannot apply the first frame's colors");
            pass();
          }
        }
        Timer {
          interval: 20
          running: true
          repeat: true
          onTriggered: {
            try {
              root.drive();
            } catch (error) {
              stop();
              root.fail(error);
            }
          }
        }
        Timer {
          id: settle
          interval: 100
          onTriggered: {
            root.attempts = root.colorConsumer.reviewAttempts;
            stable.start();
          }
        }
        Timer {
          id: stable
          interval: 100
          onTriggered: {
            try {
              root.check(root.colorConsumer.reviewAttempts === root.attempts, "no event-loop polling without a dependency change: " + root.attempts + " -> " + root.colorConsumer.reviewAttempts);
              if (root.phase === "settle-disabled") {
                root.check(WallpaperService.getWallpaper(root.name) === root.original && root.main.getThumbPath(root.first) === root.firstFrame && root.effects.indexOf(root.firstFrame) === -1, "disabled request cannot apply late colors even though its frame is ready");
                root.pass();
                return;
              }
              if (root.phase === "settle-baseline") {
                root.check(WallpaperService.getWallpaper(root.name) === root.original, "obsolete baseline receipt cannot authorize replacement colors");
                var release = root.held;
                root.held = null;
                root.phase = "baseline-replaced";
                release();
                return;
              }
              root.check(root.colorConsumer.generationFailed, "actual color consumer observes shared failure");
              if (root.mode === "failure")
                root.pass();
              else
                root.command(["cp", "--", root.work + "/valid.mp4", root.first], "repair-media");
            } catch (error) {
              root.fail(error);
            }
          }
        }
        Process {
          id: operation
          onExited: exitCode => {
            try {
              root.check(exitCode === 0, "real dependency operation");
              if (root.phase === "repair-media") {
                root.phase = "retrying";
                root.main.thumbRegenerate();
              } else if (root.phase === "baseline-denied") {
                root.phase = "baseline-failed";
                root.api.pluginSettings.enabled = true;
              } else if (root.phase === "baseline-repaired") {
                root.phase = "baseline-retrying";
                root.main.thumbRegenerate();
              } else if (root.phase === "init-repaired") {
                root.phase = "init-retrying";
                root.main.thumbRegenerate();
              } else if (root.phase === "membership-changed") {
                root.phase = "refresh-generating";
                root.main.thumbRegenerate();
              }
            } catch (error) {
              root.fail(error);
            }
          }
        }
        FileView {
          id: observed
          path: root.work + "/observed.json"
          printErrors: false
        }
        Connections {
          target: WallpaperService
          function onWallpaperChanged(screenName, path) {
            if (screenName === root.name)
              root.effects.push(path);
          }
        }
        Timer {
          interval: 25000
          running: true
          onTriggered: root.fail("generation deadline " + root.phase)
        }
      }
    }
  }
}
