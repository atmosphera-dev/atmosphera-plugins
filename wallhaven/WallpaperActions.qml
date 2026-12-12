pragma ComponentBehavior: Bound

import QtQuick

QtObject {
  id: root

  required property var pluginApi
  required property bool active
  required property string screenName
  readonly property var wallpaper: pluginApi.wallpaper
  readonly property bool busy: _intent !== null
  property var results: null
  readonly property string error: _failure && _failure.results === root.results ? _failure.message : ""
  property var _failure: null
  property var _intent: null
  readonly property var _lifetime: ({alive: true})

  function finish(intent, message) {
    root._failure = message ? {results: intent.results, message: message} : null;
    root._intent = null;
  }

  function apply(image) {
    if (!image || !active || !screenName || busy)
      return;
    root._failure = null;
    const life = root._lifetime;
    const intent = {results: root.results};
    root._intent = intent;
    wallpaper.download(image.path, image.filename, function (receipt) {
      if (!life.alive || root._intent !== intent)
        return;
      if (!receipt.ok) {
        root.finish(intent, "download-error");
      } else {
        root.wallpaper.request(receipt.path, undefined, function (settlement) {
          if (life.alive && root._intent === intent)
            root.finish(intent, settlement.ok ? "" : "apply-error");
        });
      }
    });
  }

  function cancel() {
    _intent = null;
    _failure = null;
  }

  onActiveChanged: if (!active) cancel()
  onScreenNameChanged: cancel()
  Component.onDestruction: _lifetime.alive = false
}
