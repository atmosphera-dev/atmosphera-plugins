import QtQuick
import QtTest
import "../FileItems.js" as FileItems

TestCase {
  function test_openNeighbourToEditReportsInstalledPluginOffer() {
    const owner = FileItems.fileItem("/chosen/Gauge.qml");
    const tab = {kind: "neighbour", file: "parts/Needle.qml", text: "Item {}"};
    const translate = (key, args) => `${key}: ${args.file}, ${args.plugin}`;
    const calls = [];
    for (const plugin of [{pluginId: "clock"}, null]) {
      let text;
      const result = FileItems.openNeighbourToEdit(owner, tab, item => {
        calls.push(item.path);
        return Promise.resolve({ok: true, value: {offer: {name: "Clock", plugin}}});
      }, translate);
      result.then(value => { text = value; });
      tryVerify(() => text !== undefined);
      compare(text, `${plugin ? "editor.file-part-of-plugin" : "editor.file-part-of-unaddable-plugin"}: Needle.qml, Clock`);
    }
    compare(calls, ["/chosen/parts/Needle.qml", "/chosen/parts/Needle.qml"]);
  }

  function test_pluginOfferTextReusesInstalledPluginMessages() {
    const translate = (key, args) => `${key}: ${args.file}, ${args.plugin}`;
    compare(FileItems.pluginOfferText({name: "Clock", plugin: {}}, "Needle.qml", translate),
      "editor.file-part-of-plugin: Needle.qml, Clock");
    compare(FileItems.pluginOfferText({name: "Clock", plugin: null}, "Needle.qml", translate),
      "editor.file-part-of-unaddable-plugin: Needle.qml, Clock");
    compare(FileItems.pluginOfferText(null, "Needle.qml", translate), "");
  }

  function test_neighbourPathStaysInChosenFolder() {
    const entry = FileItems.fileItem("/chosen/Gauge.qml");
    compare(FileItems.neighbourPath(entry, "Needle.qml"), "/chosen/Needle.qml");
    compare(FileItems.neighbourPath(entry, "lib/Scale.js"), "/chosen/lib/Scale.js");
    compare(FileItems.fileItem(FileItems.neighbourPath(entry, "lib/Scale.js")), null);
    for (const file of ["Gauge.qml", "../Other.qml", "/Other.qml", "lib/../Other.qml", "Dial.png"])
      compare(FileItems.neighbourPath(entry, file), null);
  }
  name: "PlaygroundFileItems"

  function test_fileKey() {
    const first = "/home/tester/Code/desk/Gauge.qml";
    const second = "/home/tester/Code/sketches/Gauge.qml";
    verify(/^file:[0-9a-f]{32}$/.test(FileItems.fileKey(first)));
    compare(FileItems.fileKey(first), FileItems.fileKey(first));
    verify(FileItems.fileKey(first) !== FileItems.fileKey(second));
  }

  function test_fileItem() {
    const path = "/home/tester/Code/desk/Rain #1.qml";
    compare(FileItems.fileItem(path), {key: FileItems.fileKey(path), kind: "file", name: "Rain #1.qml",
      folder: "/home/tester/Code/desk", path});
    compare(FileItems.fileItem("/Gauge.qml").folder, "/");
    compare(FileItems.fileItem("Gauge.qml"), null);
    compare(FileItems.fileItem("/Gauge.js"), null);
    compare(FileItems.fileItem(null), null);
  }

  function test_pillLabel() {
    const desk = FileItems.fileItem("/home/tester/desk/Gauge.qml");
    const sketches = FileItems.fileItem("/home/tester/sketches/Gauge.qml");
    const plugin = {pluginId: "source:gauge", name: "Gauge.qml"};
    compare(FileItems.pillLabel(desk, [desk, plugin]), "Gauge.qml");
    compare(FileItems.pillLabel(desk, [desk, sketches, plugin]), "Gauge.qml - desk");
    compare(FileItems.pillLabel(sketches, [desk, sketches, plugin]), "Gauge.qml - sketches");
    compare(FileItems.pillLabel(plugin, [desk, sketches, plugin]), "Gauge.qml");
  }

  function test_historyEligibility() {
    const desk = FileItems.fileItem("/home/tester/desk/Gauge.qml");
    const sketches = FileItems.fileItem("/home/tester/sketches/Gauge.qml");
    const known = [desk, sketches];
    let history, error;
    FileItems.loadHistoryKeys(known, key => Promise.resolve(key === desk.key ? "head" : ""))
      .then(keys => { history = keys; }, failure => { error = failure; });
    tryVerify(() => history || error);
    verify(!error);
    compare(FileItems.filesWithHistory(known, history), [desk]);
    verify(FileItems.setHistory(history, desk.key, true) === history);
    const forgotten = FileItems.setHistory(history, desk.key, false);
    compare(FileItems.filesWithHistory(known, forgotten), []);
    compare(FileItems.filesWithHistory(known, FileItems.setHistory(forgotten, sketches.key, true)), [sketches]);
    compare(FileItems.filesWithHistory(known, history), [desk]);
  }
}
