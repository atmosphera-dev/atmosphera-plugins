pragma ComponentBehavior: Bound

import QtQuick

QtObject {
  id: root

  required property var pluginApi
  required property bool active
  required property string screenName
  readonly property var wallpaper: pluginApi.wallpaper
  readonly property bool busy: _intent !== null
  property string error: ""
  property var _intent: null
  readonly property var _lifetime: ({alive: true})

  function finish(message) {
    root.error = message;
    root._intent = null;
  }

  function apply(image) {
    if (!image || !active || !screenName || busy)
      return;
    root.error = "";
    const life = root._lifetime;
    const intent = {cancelled: false};
    root._intent = intent;
    wallpaper.download(image.path, image.filename, function (receipt) {
      if (!life.alive || root._intent !== intent)
        return;
      if (intent.cancelled) {
        root.finish("");
      } else if (!receipt.ok) {
        root.finish("download-error");
      } else {
        root.wallpaper.request(receipt.path, undefined, function (settlement) {
          if (life.alive && root._intent === intent)
            root.finish(settlement.ok || intent.cancelled ? "" : "apply-error");
        });
      }
    });
  }

  function cancel() {
    if (_intent)
      _intent.cancelled = true;
    error = "";
  }

  onActiveChanged: if (!active) cancel()
  onScreenNameChanged: cancel()
  Component.onDestruction: _lifetime.alive = false
}
