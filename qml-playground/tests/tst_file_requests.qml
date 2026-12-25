import QtQuick
import QtTest
import "../FileItems.js" as FileItems
import "../FileRequests.js" as FileRequests

TestCase {
  name: "PlaygroundFileRequests"

  function translate(key, args) {
    return args ? `${key}: ${args.file}, ${args.plugin ?? ""}` : key;
  }

  // A host whose opens finish only when the test says so.
  function fixture(options) {
    const state = Object.assign({available: true, ready: true, presents: true, presented: 0,
      opens: [], settled: []}, options);
    state.requests = FileRequests.create({
      available: () => state.available,
      ready: () => state.ready,
      present: () => {
        ++state.presented;
        return state.presents;
      },
      openItem: item => {
        if (state.throws)
          throw new Error("no window");
        return new Promise((resolve, reject) => { state.opens.push({path: item.path, resolve, reject}); });
      },
      settled: (item, result) => {
        state.settled.push([item.name, result.ok]);
        if (state.settledThrows)
          throw new Error("no feedback");
      }
    });
    return state;
  }

  function paths(state) {
    return state.opens.map(open => open.path);
  }

  function test_requestedFileKeepsLiteralPath() {
    for (const path of ["/w/Gauge.qml", "/my widgets/Rain #1 50%20?.qml", "/Gauge.qml", "/w/..hidden/a.b.qml"])
      compare(FileRequests.requestedFile(path), FileItems.fileItem(path));
  }

  function test_requestedFileRefusal_data() {
    return ["", "Gauge.qml", "./Gauge.qml", "~/Gauge.qml", "file:///w/Gauge.qml", "/w/Gauge.js", "/w/Gauge.qml ",
      "/w/", "/w//Gauge.qml", "/w/./Gauge.qml", "/w/../Gauge.qml", "//Gauge.qml"].map(path => ({tag: path || "empty", path}));
  }

  function test_requestedFileRefusal(data) {
    compare(FileRequests.requestedFile(data.path), null);
    const state = fixture();
    compare(state.requests.open(data.path), "invalid");
    compare(state.presented, 0);
    compare(state.opens.length, 0);
  }

  function test_unavailableHostTakesNothing_data() {
    return [{tag: "engine", options: {available: false}, presented: 0},
      {tag: "window", options: {presents: false}, presented: 1}];
  }

  function test_unavailableHostTakesNothing(data) {
    const state = fixture(data.options);
    compare(state.requests.open("/w/A.qml"), "unavailable");
    compare(state.presented, data.presented);
    state.available = state.presents = true;
    state.requests.drain();
    compare(state.opens.length, 0);
  }

  function test_requestsOpenOneAtATimeInOrder() {
    const state = fixture();
    for (const path of ["/w/A.qml", "/w/B.qml", "/w/A.qml"])
      compare(state.requests.open(path), "accepted");
    compare(state.presented, 3);
    compare(paths(state), ["/w/A.qml"]);
    state.opens[0].resolve({ok: true});
    tryVerify(() => state.opens.length === 2);
    compare(state.settled, [["A.qml", true]]);
    state.opens[1].resolve({ok: true});
    tryVerify(() => state.opens.length === 3);
    state.opens[2].resolve({ok: true});
    tryVerify(() => state.settled.length === 3);
    compare(paths(state), ["/w/A.qml", "/w/B.qml", "/w/A.qml"]);
  }

  function test_coldEditorQueuesUntilReady() {
    const state = fixture({ready: false});
    compare(state.requests.open("/w/A.qml"), "accepted");
    compare(state.requests.open("/w/B.qml"), "accepted");
    compare(state.presented, 2);
    compare(state.opens.length, 0);
    state.ready = true;
    state.requests.drain();
    state.requests.drain();
    compare(paths(state), ["/w/A.qml"]);
  }

  function test_failedStartupReportsEveryQueuedFile() {
    const state = fixture({ready: false});
    state.requests.open("/w/A.qml");
    state.requests.open("/w/B.qml");
    state.available = false;
    state.requests.drain();
    compare(state.settled, [["A.qml", false], ["B.qml", false]]);
    state.available = state.ready = true;
    state.requests.drain();
    compare(state.opens.length, 0);
  }

  function test_failureDoesNotDropLaterFiles_data() {
    return [{tag: "refused", fail: open => open.resolve({ok: false})},
      {tag: "rejected", fail: open => open.reject(new Error("gone"))},
      {tag: "feedback", fail: open => open.resolve({ok: false}), options: {settledThrows: true}}];
  }

  function test_failureDoesNotDropLaterFiles(data) {
    const state = fixture(data.options);
    state.requests.open("/w/A.qml");
    state.requests.open("/w/B.qml");
    data.fail(state.opens[0]);
    tryVerify(() => state.opens.length === 2);
    compare(state.settled, [["A.qml", false]]);
    compare(state.opens[1].path, "/w/B.qml");
  }

  function test_openThatThrowsIsReported() {
    const state = fixture({throws: true});
    compare(state.requests.open("/w/A.qml"), "accepted");
    tryVerify(() => state.settled.length === 1);
    compare(state.settled, [["A.qml", false]]);
    state.throws = false;
    state.requests.open("/w/B.qml");
    compare(paths(state), ["/w/B.qml"]);
  }

  function test_closeForgetsOldRequests() {
    const state = fixture();
    state.requests.open("/w/A.qml");
    state.requests.open("/w/B.qml");
    state.requests.clear();
    compare(state.requests.open("/w/C.qml"), "accepted");
    compare(paths(state), ["/w/A.qml", "/w/C.qml"]);
    state.opens[0].resolve({ok: false});
    state.opens[1].resolve({ok: true});
    tryVerify(() => state.settled.length === 1);
    compare(state.settled, [["C.qml", true]]);
    compare(paths(state), ["/w/A.qml", "/w/C.qml"]);
    compare(state.presented, 3);
  }

  function test_fileToShowIgnoresEarlierPresentation() {
    const item = FileItems.fileItem("/w/A.qml");
    const result = {ok: true, value: {item}};
    compare(FileRequests.fileToShow(result, 2, 2), item);
    compare(FileRequests.fileToShow(result, 1, 2), null);
    compare(FileRequests.fileToShow({ok: true, value: {offer: {}}}, 2, 2), null);
    compare(FileRequests.fileToShow({ok: false}, 2, 2), null);
  }

  function test_openNotice() {
    const item = FileItems.fileItem("/w/A.qml");
    compare(FileRequests.openNotice(item, {ok: true, value: {item}}, translate), null);
    compare(FileRequests.openNotice(item, {ok: false, error: "raw diagnostic"}, translate),
      {kind: "error", title: "panel.title", description: "editor.file-open-failed: A.qml, "});
    compare(FileRequests.openNotice(item, {ok: false, libraryMessage: "Authored"}, translate).description, "Authored");
    for (const [plugin, key] of [[{}, "editor.file-part-of-plugin"], [null, "editor.file-part-of-unaddable-plugin"]])
      compare(FileRequests.openNotice(item, {ok: true, value: {offer: {name: "Clock", plugin}}}, translate),
        {kind: "warning", title: "panel.title", description: key + ": A.qml, Clock"});
  }
}
