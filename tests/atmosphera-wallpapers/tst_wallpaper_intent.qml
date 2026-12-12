import QtQuick
import QtTest
import "../../atmosphera-wallpapers" as Plugin

TestCase {
  id: test
  name: "AtmospheraWallpapersIntent"

  Component {
    id: facade

    QtObject {
      property string favoriteAppearance: "light"
      property bool favoriteLinkedAppearances: false
      readonly property var favoritePaths: []
      readonly property var downloads: []
      readonly property var requests: []
      readonly property var starred: []
      readonly property var applied: ({light: "/original-light.png", dark: "/original-dark.png"})
      signal favoritesChanged(string path)

      function download(url, name, callback, digest) {
        downloads.push(callback);
      }

      function request(path, target, callback) {
        requests.push({path: path, target: target, callback: callback});
        if (target?.slot && target.slot !== favoriteAppearance) {
          callback({ok: false, reason: "target-conflict"});
          return;
        }
        applied[favoriteAppearance] = path;
      }

      function setFavorite(path, on) {
        starred.push({path: path, on: on, slot: favoriteAppearance});
        return true;
      }
    }
  }

  Component {
    id: catalog

    Plugin.WallpaperCatalog {
      active: true
      screenName: "tester-output"

      // This fixture controls the image download callbacks, not index loading.
      function load() {}
    }
  }

  function startCatalog() {
    const wallpaper = createTemporaryObject(facade, test);
    const api = {wallpaper: wallpaper, state: {}, saveState: () => {}};
    return createTemporaryObject(catalog, test, {pluginApi: api});
  }

  function picture(id) {
    return {id: id, file: id + ".png", fileName: id + ".png", title: id};
  }

  function release(wallpaper, index, id) {
    wallpaper.downloads[index]({ok: true, path: "/" + id + ".png"});
  }

  function test_unlinkedAppearance_data() {
    return [{tag: "apply", star: false}, {tag: "star", star: true}];
  }

  function test_unlinkedAppearance(row) {
    const view = startCatalog();
    const wallpaper = view.wallpaper;
    view.download(picture("old"), row.star);
    compare(wallpaper.downloads.length, 1);
    wallpaper.favoriteAppearance = "dark";
    release(wallpaper, 0, "old");
    compare(wallpaper.requests.length, 0);
    compare(wallpaper.starred.length, 0);
    compare(wallpaper.applied.dark, "/original-dark.png");
    compare(wallpaper.applied.light, "/original-light.png");
  }

  function test_currentAppearanceIsExplicit() {
    const view = startCatalog();
    const wallpaper = view.wallpaper;
    wallpaper.favoriteAppearance = "dark";
    view.download(picture("new"), false);
    release(wallpaper, 0, "new");
    compare(wallpaper.requests.length, 1);
    compare(wallpaper.requests[0].target, {slot: "dark"});
    compare(wallpaper.applied.dark, "/new.png");
    compare(wallpaper.applied.light, "/original-light.png");
    wallpaper.requests[0].callback({ok: true});
    verify(!view.busy);
  }

  function test_cancelRejectsLateCallbacks_data() {
    return [{tag: "old-download-first", applying: false, oldFirst: true},
      {tag: "new-download-first", applying: false, oldFirst: false},
      {tag: "old-write-first", applying: true, oldFirst: true},
      {tag: "new-write-first", applying: true, oldFirst: false}];
  }

  function test_cancelRejectsLateCallbacks(row) {
    const view = startCatalog();
    const wallpaper = view.wallpaper;
    view.download(picture("old"), false);
    if (row.applying)
      release(wallpaper, 0, "old");
    verify(view.busy);
    wallpaper.favoriteAppearance = "dark";
    verify(!view.busy);
    compare(view.notice, null);
    view.download(picture("new"), false);
    compare(wallpaper.downloads.length, 2);
    const releaseOld = () => row.applying ? wallpaper.requests[0].callback({ok: false}) : release(wallpaper, 0, "old");
    const releaseNew = () => release(wallpaper, 1, "new");
    if (row.oldFirst)
      releaseOld();
    verify(view.busy);
    compare(view.notice.title, "new");
    releaseNew();
    const request = wallpaper.requests[wallpaper.requests.length - 1];
    compare(request.path, "/new.png");
    request.callback({ok: true});
    if (!row.oldFirst)
      releaseOld();
    verify(!view.busy);
    compare(view.notice, null);
    compare(wallpaper.requests.length, row.applying ? 2 : 1);
    compare(wallpaper.applied.dark, "/new.png");
    compare(wallpaper.applied.light, row.applying ? "/old.png" : "/original-light.png");
  }
}
