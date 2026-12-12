import QtQuick
import QtTest
import "../../wallhaven" as Wallhaven

TestCase {
  id: test
  name: "WallhavenActions"

  property var downloads: []
  property var requests: []
  readonly property var image: ({path: "https://w.wallhaven.cc/full/ab/wallhaven-abcdef.jpg", filename: "wallhaven-abcdef.jpg"})

  Component {
    id: factory
    Wallhaven.WallpaperActions {
      active: true
      screenName: "first"
      pluginApi: ({wallpaper: {
        download: (url, filename, done) => test.downloads.push({url, filename, done}),
        request: (path, target, done) => test.requests.push({path, target, done})
      }})
    }
  }

  function init() {
    downloads = [];
    requests = [];
  }

  function test_targetChangeReleasesOldIntent() {
    const actions = createTemporaryObject(factory, test);
    verify(actions);
    actions.apply(image);
    verify(actions.busy);
    actions.screenName = "second";
    verify(!actions.busy);
    actions.apply(image);
    compare(downloads.length, 2);
    downloads[0].done({ok: true, path: "/pictures/retired.jpg"});
    compare(requests.length, 0);
    verify(actions.busy);
    downloads[1].done({ok: true, path: "/pictures/wallhaven-abcdef.jpg"});
    compare(requests.length, 1);
    compare(requests[0].path, "/pictures/wallhaven-abcdef.jpg");
    compare(requests[0].target, undefined);
    requests[0].done({ok: true});
    verify(!actions.busy);
  }

  function test_actionErrorDoesNotCarryToAnotherResultSet() {
    const actions = createTemporaryObject(factory, test);
    verify(actions);
    actions.apply(image);
    downloads[0].done({ok: false});
    compare(actions.error, "download-error");
    actions.results = [image];
    compare(actions.error, "");
    actions.apply(image);
    actions.results = [];
    downloads[1].done({ok: false});
    compare(actions.error, "");
    verify(!actions.busy);
  }
}
