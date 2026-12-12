pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "Query.js" as Query

QtObject {
  id: root

  required property var pluginApi
  required property bool active
  required property string filterText
  readonly property var settings: pluginApi.pluginSettings
  readonly property string apiKey: Quickshell.env("ATMOSPHERA_WALLHAVEN_API_KEY") || settings.apiKey || ""
  readonly property string firstPageUrl: Query.searchUrl(filterText, filters, 1, "")
  readonly property var filters: ({
    apiKey: apiKey, categories: settings.categories, purity: settings.purity,
    sorting: settings.sorting, order: settings.order, ratios: settings.ratios,
    resolutionMode: settings.resolutionMode, resolutionWidth: settings.resolutionWidth,
    resolutionHeight: settings.resolutionHeight
  })

  readonly property bool loading: debounce.running || _xhr !== null
  property var result: ({images: [], page: 1, lastPage: 1, seed: ""})
  property var _xhr: null
  property bool _ready: false

  function restart() {
    if (!_ready)
      return;
    root.cancel();
    if (active)
      debounce.restart();
  }

  function cancel() {
    debounce.stop();
    deadline.stop();
    const xhr = root._xhr;
    if (xhr) {
      root._xhr = null;
      xhr.onreadystatechange = null;
      xhr.abort();
    }
  }

  function showPage(requested) {
    const page = Query.pageNumber(requested, result.lastPage ?? 1);
    if (active && !loading && page && page !== result.page)
      root.load(page, result.seed);
  }

  function load(page, seed) {
    const xhr = new XMLHttpRequest();
    root._xhr = xhr;
    xhr.onreadystatechange = function () {
      if (xhr.readyState !== XMLHttpRequest.DONE || root._xhr !== xhr)
        return;
      deadline.stop();
      xhr.onreadystatechange = null;
      root.result = Query.parseResponse(xhr.status, xhr.responseText, page);
      root._xhr = null;
    };
    xhr.open("GET", page === 1 && !seed ? root.firstPageUrl : Query.searchUrl(root.filterText, root.filters, page, seed));
    deadline.restart();
    xhr.send();
  }

  onFirstPageUrlChanged: restart()
  onActiveChanged: restart()
  Component.onCompleted: {
    _ready = true;
    restart();
  }
  Component.onDestruction: cancel()

  property Timer debounce: Timer {
    interval: 500
    onTriggered: root.load(1, "")
  }

  property Timer deadline: Timer {
    interval: 15000
    onTriggered: {
      root.result = Query.parseResponse(0, "", 1);
      root.cancel();
    }
  }
}
