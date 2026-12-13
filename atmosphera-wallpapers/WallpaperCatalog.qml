pragma ComponentBehavior: Bound

import QtQuick
import "Catalog.js" as Catalog

QtObject {
  id: root

  required property var pluginApi
  readonly property var wallpaper: root.pluginApi.wallpaper
  required property string screenName
  required property bool active
  readonly property string appearance: root.wallpaper?.favoriteAppearance ?? ""

  property var indexResult: ({state: "loading", pictures: []})
  property var notice: null
  readonly property bool busy: _intent !== null
  readonly property string baseUrl: Catalog.baseUrl

  property var _xhr: null
  property var _intent: null
  readonly property var _lifetime: ({alive: true})
  property var _favorites: ({})

  function load() {
    if (_xhr)
      return;
    root.indexResult = {state: "loading", pictures: []};
    const xhr = new XMLHttpRequest();
    const life = root._lifetime;
    root._xhr = xhr;
    xhr.onreadystatechange = function () {
      if (life.alive && xhr.readyState === XMLHttpRequest.DONE && root._xhr === xhr)
        root.finishLoad(Catalog.indexResponse(xhr.status, xhr.responseText));
    };
    xhr.open("GET", root.baseUrl + "index.json");
    root._deadline.restart();
    xhr.send();
  }

  function finishLoad(result) {
    const xhr = root._xhr;
    root._xhr = null;
    root._deadline.stop();
    xhr.onreadystatechange = null;
    root.indexResult = result;
  }

  function expireLoad() {
    const xhr = root._xhr;
    if (xhr) {
      root.finishLoad(Catalog.indexResponse(0, ""));
      xhr.abort();
    }
  }

  function favoritePath(picture): string {
    return Catalog.savedPath(root.pluginApi.state.wallpaperPaths, picture);
  }

  function rememberDownload(picture, path) {
    const state = root.pluginApi.state;
    if (Catalog.savedPath(state.wallpaperPaths, picture) === path)
      return;
    state.wallpaperPaths = Catalog.withSavedPath(state.wallpaperPaths, picture, path);
    root.pluginApi.saveState();
  }

  function favorite(picture): var {
    return root._favorites[root.favoritePath(picture)] ?? null;
  }

  function refreshFavorites() {
    const entries = {};
    for (const path of root.wallpaper?.favoritePaths ?? [])
      entries[path] = root.wallpaper.favorite(path);
    root._favorites = entries;
  }

  function shouldStar(favoriteEntry): bool {
    return Catalog.favoriteIntent(favoriteEntry, root.wallpaper?.favoriteAppearance, root.wallpaper?.favoriteLinkedAppearances);
  }

  function toggleFavorite(picture) {
    if (root.shouldStar(root.favorite(picture)))
      root.download(picture, true);
    else if (root.wallpaper.setFavorite(root.favoritePath(picture), false))
      root.notice = null;
    else
      root.notice = {state: "favoriteFailed"};
  }

  function download(picture, star) {
    if (!root.active || root.busy || !root.screenName)
      return;
    const life = root._lifetime;
    const intent = {picture: picture, star: star, screenName: root.screenName, appearance: root.appearance};
    root._intent = intent;
    root.notice = {state: "downloading", title: picture.title};
    root.wallpaper.download(root.baseUrl + picture.file, picture.fileName, function (receipt) {
      if (life.alive && root.ownsIntent(intent))
        root.downloadFinished(intent, receipt);
    }, picture.sha256);
  }

  function ownsIntent(intent): bool {
    return root._intent === intent && root.active && intent.screenName === root.screenName && intent.appearance === root.appearance;
  }

  function downloadFinished(intent, receipt) {
    const download = Catalog.downloadResult(receipt, intent.picture);
    if (!download.path) {
      root.finishIntent(download.notice);
      return;
    }
    root.rememberDownload(intent.picture, download.path);
    if (!root.ownsIntent(intent))
      return;
    if (intent.star) {
      const accepted = root.wallpaper.setFavorite(download.path, true);
      root.finishIntent(accepted ? null : {state: "favoriteFailed"});
      return;
    }
    const life = root._lifetime;
    root.wallpaper.request(download.path, {slot: intent.appearance}, function (receipt) {
      if (life.alive && root.ownsIntent(intent))
        root.finishIntent(receipt.ok ? null : {state: "applyFailed"});
    });
  }

  function finishIntent(result) {
    root.notice = result;
    root._intent = null;
  }

  function cancelIntent() {
    if (root._intent)
      root.finishIntent(null);
  }

  onActiveChanged: if (!active) root.cancelIntent()
  onScreenNameChanged: root.cancelIntent()
  onAppearanceChanged: root.cancelIntent()
  Component.onCompleted: {
    root.refreshFavorites();
    root.load();
  }
  Component.onDestruction: {
    root._lifetime.alive = false;
    if (root._xhr) {
      root._xhr.onreadystatechange = null;
      root._xhr.abort();
    }
  }

  property Timer _deadline: Timer {
    interval: 15000
    onTriggered: root.expireLoad()
  }

  property Connections _favoriteEvents: Connections {
    target: root.wallpaper
    function onFavoritesChanged() { root.refreshFavorites(); }
  }
}
