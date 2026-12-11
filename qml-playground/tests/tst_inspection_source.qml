import QtQuick
import QtTest
import "../editor/InspectionSource.js" as Inspection
import "../editor/SourceMarkers.js" as Markers
import "../editor/ValueLiterals.js" as Values

TestCase {
  id: checks
  name: "InspectionSource"
  when: windowShown

  function test_describe() {
    const text = `import QtQuick as Q
import "../Code.js" as Code
Q.Item {
  id: root
  required property Q.Item child
  readonly property var layout: pluginApi.layout
  signal chosen(int index)
  function total(p: int, q = make(1, 2)): int { return p + q }
  property var callback: function hidden() { return 1 }
  component Row: Q.Item { id: row; function total() { return 1 } }
}`;
    const data = Inspection.describe("lib/Panel.qml", text);
    const object = data.objects[0];
    compare(object.id, "root");
    compare(object.key, "lib/Panel.qml:3:1");
    compare(object.signals, ["chosen"]);
    compare(object.properties, [
      {name: "child", type: "Q.Item", line: 5, chain: []},
      {name: "layout", type: "var", line: 6, chain: ["pluginApi", "layout"]},
      {name: "callback", type: "var", line: 9, chain: ["function"]}
    ]);
    compare(object.methods, [{name: "total", params: ["p", "q"], effectKey: "lib/Panel.qml:3:1.total"}]);
    compare(data.objects[1].inlineName, "Row");
    compare(data.objects[1].parent, object.key);
    compare(data.imports.get("Code"), {file: "Code.js", line: 2});
    const start = text.lastIndexOf("total");
    compare(Inspection.declarationForPart(data, {start, end: start + 5}).key, data.objects[1].key);
    compare(Inspection.declarationForPart(data, {start: 0, end: 8}), null);
  }

  function test_describeScript() {
    const data = Inspection.describe("Calendar.js", ".pragma library\nfunction shiftMonth(month, offset) { return month }\nconst helper = function ignored() {};");
    compare(data.objects, []);
    compare(data.methods, [{name: "shiftMonth", params: ["month", "offset"], effectKey: "Calendar.js.shiftMonth"}]);
  }

  function test_relativePath() {
    compare(Inspection.relativePath("a/b/Panel.qml", "../../Calendar.js"), "Calendar.js");
    compare(Inspection.relativePath("Panel.qml", "../Calendar.js"), "");
    compare(Inspection.relativePath("Panel.qml", "file:///Calendar.js"), "");
    compare(Inspection.relativePath("Panel.qml", "/Calendar.js"), "");
  }

  function test_sourcesFor() {
    const data = Inspection.sourcesFor({"Panel.qml": "Item { id: panel }", "Tools.js": "function title() { return 'Title' }"});
    compare([...data.files.keys()], ["Panel.qml", "Tools.js"]);
    compare(data.objects.get("Panel.qml:1:1").id, "panel");
    compare(data.files.get("Tools.js").methods[0].name, "title");
  }

  function test_settledFrame() {
    const staged = {generation: 2, root: "/previews/generation-2", admissions: {panel: {admitted: true}}};
    const loaded = {generation: 2, requestId: "2:clock/panel", status: "loaded", serving: "generation-2"};
    verify(Inspection.settledFrame(staged, "panel", "clock/panel", loaded));
    verify(!Inspection.settledFrame(null, "panel", "clock/panel", loaded));
    verify(!Inspection.settledFrame(staged, "barWidget", "clock/panel", loaded));
    verify(!Inspection.settledFrame(staged, "panel", "weather/panel", loaded));
    for (const drift of [{generation: 1}, {serving: "generation-1"}, {status: "loading"}, {status: "failed"}])
      verify(!Inspection.settledFrame(staged, "panel", "clock/panel", Object.assign({}, loaded, drift)));
  }

  function test_previewRead() {
    const path = "Panel.qml";
    const text = `import QtQuick
Item {
  id: root
  width: 128; height: 64
  property int a: 2
  property int b: 3
  property int count: 0
  property alias indirect: root.count
  property int witness: root.a
  function total() { return a + b }
  function bump() { count += 1 }
  function scaled(f) { return a * f }
  function stamp() { console.log(a) }
}`;
    const fixture = createTemporaryQmlObject(Markers.markSource(text, path).text, checks, "SettledInspection.qml");
    const index = Inspection.sourcesFor({[path]: text});
    const object = index.files.get(path).objects[0];
    const effects = {[object.key + ".total"]: "reads", [object.key + ".bump"]: "changes", [object.key + ".scaled"]: "reads"};
    const receipt = {admitted: true, sources: [path], reflectionSafe: true, functionEffects: effects};
    const staged = {generation: 2, root: "/previews/two", sources: {[path]: text}, inspection: index, admissions: {panel: receipt}};
    const loaded = {status: "loaded", serving: "two", generation: 2, requestId: "2:clock/panel"};
    let lookedUp = 0;
    const frame = {file: path, role: "panel", hostId: "clock/panel", attempt: loaded,
      itemsFor: location => { ++lookedUp; compare(location, "Panel.qml:2"); return [fixture]; }};
    const data = {nativeTypes: Inspection.nativeTypes({"qt-Item": {lazy: []}}), shellTypes: new Map()};
    const rootPart = Markers.partAt(text, 9, 25);
    const memberPart = Markers.partAt(text, 9, 30);
    compare(rootPart.chain, ["root"]);
    compare(memberPart.chain, ["root", "a"]);
    const pending = Inspection.resolvePart(null, path, text, rootPart, [frame], data);
    compare(pending.state, "catchingUp");
    frame.attempt = Object.assign({}, loaded, {serving: "one"});
    compare(Inspection.resolvePart(staged, path, text, rootPart, [frame], data).state, "catchingUp");
    frame.attempt = Object.assign({}, loaded, {status: "failed"});
    compare(Inspection.resolvePart(staged, path, text, rootPart, [frame], data).state, "error");
    frame.attempt = loaded;
    compare(Inspection.resolvePart(staged, path, text + "\n", rootPart, [frame], data).state, "catchingUp");
    compare(lookedUp, 0);
    compare(Inspection.resolvePart(staged, path, text, memberPart, [frame], data).value, 2);
    for (let i = 0; i < 3; ++i) {
      const read = Inspection.resolvePart(staged, path, text, rootPart, [frame], data);
      verify(read.value === fixture);
      compare(read.part.declaredType, "Item");
      compare(read.part.declaration, {file: path, line: 2, here: false});
      const members = Values.membersOf(read.value, "Item", read.part);
      compare(members.properties.find(row => row.name === "indirect").state, "unchecked");
      compare(members.methods.find(row => row.name === "bump").state, "sideEffects");
      compare(members.methods.find(row => row.name === "scaled").state, "needsArgs");
      compare(members.methods.find(row => row.name === "stamp").state, "unchecked");
      const results = Values.safeResults(read.value, "Item", members.methods, ["total", "bump", "scaled", "stamp"], read.part);
      compare(results.total, {state: "result", value: 5});
      compare(Object.keys(results), ["total"]);
    }
    compare(fixture.count, 0);
  }

  function test_sourceOnlyParts() {
    const text = `import QtQuick
import "Code.js" as Code
Rectangle { color: "transparent"; property int side: 4; Layout.fillWidth: true }`;
    const from = Inspection.sourcesFor({"Panel.qml": text, "Code.js": "function sum(x) { return x }"});
    const source = from.files.get("Panel.qml");
    const object = source.objects[0];
    const environment = {index: from, nativeTypes: Inspection.nativeTypes({"qt-Rectangle": {lazy: []}})};
    const colour = Inspection.staticPart(source, object, text, Markers.partAt(text, 3, 24), environment);
    compare(Values.literalFor(colour.value, colour.part), '"transparent"');
    const imported = Inspection.staticPart(source, object, text, {kind: "chain", chain: ["Code"]}, environment);
    compare(imported.part.importedFile, "Code.js");
    compare(imported.part.methods.map(row => row.name), ["sum"]);
    compare(Inspection.staticPart(source, object, text, {kind: "binding", chain: ["Layout", "fillWidth"]}, environment).state, "attached");
    const types = Inspection.shellTypes({"s/Theme.qml": "QtObject { component Values: QtObject {} }"});
    compare(types.get("Theme").file, "s/Theme.qml");
    compare(types.get("Values").parent, types.get("Theme").key);
  }

  function test_scope() {
    const path = "Scope.qml";
    const text = `import QtQuick
Item {
  id: root
  property int count: 7
  property int plain: count
  function local() { const count = 12; return count }
  function parameter(root) { return root.count }
  function destructured() { const {n: count} = {n: 12}; return count }
  function unshadowed() { const other = 12; return count + other }
  property var callback: function count() { return count.name }
  function conditional() { if (count > 0) { return count } }
  function caught() { try { throw 12 } catch (count) { return count } }
  function typed(count: int): int { return count }
}`;
    const fixture = createTemporaryQmlObject(Markers.markSource(text, path).text, checks, "ScopeFixture.qml");
    const index = Inspection.sourcesFor({[path]: text});
    const staged = {generation: 1, root: "/previews/one", sources: {[path]: text}, inspection: index,
      admissions: {panel: {admitted: true, sources: [path], reflectionSafe: true}}};
    const frame = {file: path, role: "panel", hostId: "scope/panel",
      attempt: {status: "loaded", serving: "one", generation: 1, requestId: "1:scope/panel"}, itemsFor: () => [fixture]};
    const lines = text.split("\n");
    const read = line => Inspection.resolvePart(staged, path, text,
      Markers.partAt(text, line, lines[line - 1].lastIndexOf("count") + 1), [frame], {});
    compare(read(5).value, 7);
    compare(read(6).state, "unchecked");
    compare(read(7).state, "unchecked");
    compare(read(8).state, "unchecked");
    compare(read(9).value, 7);
    compare(read(10).state, "unchecked");
    compare(read(11).value, 7);
    compare(read(12).state, "unchecked");
    compare(read(13).state, "unchecked");
  }

  function test_literalTokens_data() {
    return [
      {tag: "single", raw: "'don\\'t \\" + '"' + "quote'", value: 'don\'t "quote'},
      {tag: "escapes", raw: '"\\t\\x21\\u00e9\\u{1F331}\\\nend"', value: "\t!\u00e9\u{1f331}end"},
      {tag: "signed-trivia", raw: "- /* gap */ 0x20", value: -32},
      {tag: "positive", raw: "+ 0b101", value: 5}
    ];
  }

  function test_literalTokens(row) {
    const prefix = "Item { property var witness: ";
    const text = prefix + row.raw + " }";
    const part = Markers.partAt(text, 1, prefix.length + 1);
    compare(text.slice(part.start, part.end), row.raw);
    const read = Inspection.sourceValue(text, part, {});
    compare(read.state, "value");
    compare(read.value, row.value);
  }

  function test_qualifiedNativeReads() {
    const path = "Native.qml";
    const text = "import QtQuick as Q\nQ.Item { width: 42 }";
    const fixture = createTemporaryQmlObject(Markers.markSource(text, path).text, checks, "NativeFixture.qml");
    const part = Markers.partAt(text, 2, 10);
    const catalog = {"qt-Item": {properties: ["width"], lazy: []}};
    for (const [source, expected] of [[text, "value"], ["import QtQuick\nimport Unrelated as Q\nQ.Item { width: 42 }", "unchecked"]]) {
      const index = Inspection.sourcesFor({[path]: source});
      const metadata = index.files.get(path);
      const origin = Inspection.typeOrigin(metadata.objects[0], index, {nativeTypes: Inspection.nativeTypes(catalog)});
      compare(origin.declaredType, "Item");
      compare(origin.nativeType, expected === "value" ? "Item" : undefined);
      const environment = {index, nativeTypes: Inspection.nativeTypes(catalog), receipt: {sources: [path]}};
      const read = Inspection.partOnItem(fixture, metadata.objects[0], metadata, part, environment);
      compare(read.state, expected);
      compare(read.value, expected === "value" ? 42 : undefined);
    }
  }

  function test_repeaterScene_data() {
    return [
      {tag: "inline", delegate: "delegate: Item { width: 32; height: 32 }", count: 2, value: true},
      {tag: "default-child", delegate: "Item { width: 32; height: 32 }", count: 2, value: true},
      {tag: "second-delegate-visible", delegate: "delegate: Item { required property int index; visible: index === 1; width: 32; height: 32 }", count: 2, value: true},
      {tag: "empty-with-visible-same-line-sibling", delegate: "delegate: Item { width: 32; height: 32 }", count: 0, value: false},
      {tag: "hidden", delegate: "Item { visible: false; width: 32; height: 32 }", count: 2, value: false},
      {tag: "reusable-id", delegate: "delegate: Item { id: reusable; width: 32; height: 32 }", count: 2, value: false},
      {tag: "component-block", delegate: "delegate: Component { Item { width: 32; height: 32 } }", count: 2, value: false},
      {tag: "external", delegate: "delegate: elsewhere", count: 2, value: false},
      {tag: "shadowed", delegate: "Item { width: 32; height: 32 }", count: 2, value: false, shadow: true}
    ];
  }

  function test_repeaterScene(row) {
    const path = "Panel.qml";
    const text = `import QtQuick as Q
${row.shadow ? "import QtQuick" : ""}
Q.Item {
  width: 200; height: 200
  property int calls: 0
  Q.Component { id: elsewhere; Q.Item { width: 32; height: 32 } }
  ${row.shadow ? "Repeater" : "Q.Repeater"} {
    property int witness: 7
    model: ${row.count}
    function itemAt(i) { ++parent.calls; return null }
    ${row.delegate.replace(/\b(Item|Component)\b/g, "Q.$1")} } Q.Item { width: 24; height: 24 }
}`;
    const fixture = Qt.createQmlObject(Markers.markSource(text, path).text, checks.parent, "SceneInspection.qml");
    verify(fixture.visible);
    const index = Inspection.sourcesFor(row.shadow ? {[path]: text, "Repeater.qml": "Item {}"} : {[path]: text});
    const staged = {generation: 2, root: "/previews/two", sources: {[path]: text}, inspection: index,
      admissions: {panel: {admitted: true, sources: [path], reflectionSafe: true}}};
    const frame = {file: path, role: "panel", hostId: "clock/panel",
      attempt: {status: "loaded", serving: "two", generation: 2, requestId: "2:clock/panel"},
      itemsFor: (location, includeEmpty) => fixture.children.filter(item => item.visible && item.__pgLoc === location
        && (includeEmpty || (item.width > 0 && item.height > 0)))};
    const data = {nativeTypes: Inspection.nativeTypes({"qt-Repeater": {lazy: []}}), shellTypes: new Map()};
    const pointed = (name, line) => {
      const start = text.indexOf(line) + line.indexOf(name);
      return {kind: "binding", chain: [name], start, end: start + name.length};
    };
    try {
      const read = Inspection.resolvePart(staged, path, text, pointed("witness", "property int witness:"), [frame], data);
      compare(read.state, row.value ? "value" : "unchecked");
      compare(read.value, row.value ? 7 : undefined);
      const model = Inspection.resolvePart(staged, path, text, pointed("model", "\n    model:"), [frame], data);
      compare(model.state, "unchecked");
      compare(model.value, undefined);
      compare(fixture.calls, 0);
    } finally {
      fixture.destroy();
    }
  }

  function test_repeaterModelData() {
    const path = "Panel.qml";
    const text = `import QtQuick
Item {
  width: 200; height: 200
  Repeater {
    model: [{offset: -1, label: "previous"}]
    delegate: Item {
      width: 32; height: 32
      required property var modelData
      property string caption: modelData.label
    }
  }
}`;
    const fixture = Qt.createQmlObject(Markers.markSource(text, path).text, checks.parent, "ModelDataInspection.qml");
    try {
      const index = Inspection.sourcesFor({[path]: text});
      const receipt = {admitted: true, sources: [path], reflectionSafe: true};
      const staged = {generation: 3, root: "/previews/three", sources: {[path]: text}, inspection: index,
        admissions: {panel: receipt}};
      const frame = {file: path, role: "panel", hostId: "clock/panel",
        attempt: {status: "loaded", serving: "three", generation: 3, requestId: "3:clock/panel"},
        itemsFor: location => fixture.children.filter(item => item.visible && item.__pgLoc === location && item.width > 0)};
      const part = Markers.partAt(text, 9, 35);
      compare(part.chain, ["modelData"]);
      const read = Inspection.resolvePart(staged, path, text, part, [frame], {shellTypes: new Map()});
      compare(read.state, "value");
      const members = Values.membersOf(read.value, "object", read.part);
      compare(members.properties.find(row => row.name === "offset")?.value, -1);
      compare(Values.wholeLiteralFor(read.value, read.part), [{text: '{label: "previous", offset: -1}', label: "JavaScript"}]);
      compare(Values.membersOf(read.value, "object", {reflectionSafe: true}).state, "unchecked");
      let calls = 0;
      const spoof = {get [Symbol.toStringTag]() { ++calls; return "V4ReferenceObject"; }};
      compare(Values.membersOf(spoof, "object", {reflectionSafe: false, detachedVariant: true}).state, "unchecked");
      compare(calls, 0);
    } finally {
      fixture.destroy();
    }
  }

  function test_recordedCallReads() {
    const path = "Panel.qml";
    const text = `import QtQuick
Item {
  width: 200; height: 200
  property int runs: 0
  function record() { ++runs; return undefined }
  function dates() { return [new Date(2026, 11, 1), new Date(2026, 11, 2)] }
  signal tapped()
  onTapped: record()
  Repeater {
    model: dates()
    delegate: Item {
      id: cell
      width: 32; height: 32
      required property int index
      function seat(n) { return n }
      function witness(n) { return seat(n) }
    }
  }
}`;
    const fixture = Qt.createQmlObject(Markers.markSource(text, path).text, checks.parent, "CallInspection.qml");
    try {
      const receipt = {admitted: true, sources: [path], reflectionSafe: true};
      const index = Inspection.sourcesFor({[path]: text});
      const staged = {generation: 3, root: "/previews/three", sources: {[path]: text}, inspection: index, admissions: {panel: receipt}};
      const frame = {file: path, role: "panel", hostId: "clock/panel",
        attempt: {status: "loaded", serving: "three", generation: 3, requestId: "3:clock/panel"},
        itemsFor: (location, includeEmpty) => [fixture].concat(fixture.children).filter(item => item.__pgLoc === location
          && item.visible && (includeEmpty || item.width > 0 && item.height > 0))};
      const nativeTypes = Inspection.nativeTypes({"qt-Repeater": {lazy: []}});
      const read = (line, name) => Inspection.resolvePart(staged, path, text,
        Markers.partAt(text, line, text.split("\n")[line - 1].indexOf(name) + 1), [frame], {nativeTypes});
      const called = read(10, "dates");
      compare(called.state, "value");
      verify(called.value === read(10, "model").value);
      compare(Values.typeNameOf(called.value, called.part).name, "Array");
      compare(Values.typeNameOf(called.value[0], called.part).name, "Date");
      const repeated = () => read(16, "seat");
      const seats = fixture.children.filter(item => item.__pgLoc === "Panel.qml:11");
      compare(seats.length, 2);
      compare(read(10, "model").value.length, 2);
      compare(repeated().state, "notRun");
      verify(!repeated().varies);
      seats[1].witness(2);
      compare(repeated().state, "value");
      compare(repeated().value, 2);
      verify(repeated().varies);
      seats[0].witness(2);
      compare(repeated().value, 2);
      verify(!repeated().varies);
      seats[0].witness(1);
      compare(repeated().value, 1);
      verify(repeated().varies);
      const both = frame.itemsFor;
      frame.itemsFor = (location, includeEmpty) => {
        const items = both(location, includeEmpty);
        return location === "Panel.qml:9" ? items.concat(items) : items;
      };
      compare(read(10, "model").state, "unchecked");
      frame.itemsFor = both;
      for (let i = 0; i < 3; ++i)
        compare(read(8, "record").state, "notRun");
      compare(fixture.runs, 0);
      fixture.tapped();
      compare(read(8, "record").state, "value");
      compare(read(8, "record").value, undefined);
      compare(fixture.runs, 1);
      receipt.reflectionSafe = false;
      const opaque = read(10, "model");
      compare(Values.membersOf(opaque.value, "object", opaque.part).state, "unchecked");
      const colliding = Inspection.sourcesFor({[path]: "Item { property var __pgCalls: ({}) }"});
      compare(colliding.objects.size, 0);
      const root = index.files.get(path).objects[0];
      const rows = Values.membersOf(fixture, "Item", Inspection.objectFacts(root, {}, receipt, {panel: true}));
      verify(!rows.properties.concat(rows.methods).some(row => row.name.startsWith("__pg")));
      const wrongOwner = index.files.get(path).objects[1];
      compare(Inspection.readCall(fixture, wrongOwner, "unproven", {index, receipt}).state, "unchecked");
      frame.attempt = Object.assign({}, frame.attempt, {status: "failed"});
      compare(read(10, "model").state, "error");
    } finally {
      fixture.destroy();
    }
  }
}
