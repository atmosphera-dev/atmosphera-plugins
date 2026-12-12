import QtQuick
import QtTest
import "../editor/SourceMarkers.js" as Markers
import "../editor/CardState.js" as Card
import "../Preview.js" as Preview

TestCase {
  name: "SourceMarkers"

  function test_partAt_data() {
    return [
      {tag: "property", code: "  |color: cell.today ? root.theme.mPrimary : 'transparent'", kind: "binding", span: "color", chain: ["color"], binding: "color"},
      {tag: "declared", code: "  readonly property int |count: 12", kind: "binding", span: "count", chain: ["count"], binding: "count", type: "int"},
      {tag: "type", code: "  readonly property |int count: 12"},
      {tag: "group-head", code: "  |font.pointSize: 12", kind: "binding", span: "font", chain: ["font"], binding: "font.pointSize"},
      {tag: "group-tail", code: "  font.|pointSize: 12", kind: "binding", span: "font.pointSize", chain: ["font", "pointSize"], binding: "font.pointSize"},
      {tag: "chain", code: "  color: root.the|me.mPrimary", kind: "chain", span: "root.theme", chain: ["root", "theme"]},
      {tag: "optional", code: "  width: layout?.workArea?.|width", kind: "chain", span: "layout?.workArea?.width", chain: ["layout", "workArea", "width"]},
      {tag: "enum", code: "  alignment: Text.|AlignLeft", kind: "chain", span: "Text.AlignLeft", chain: ["Text", "AlignLeft"]},
      {tag: "qualifier", code: "  date: |Calendar.shiftMonth(now, 0)", kind: "chain", span: "Calendar", chain: ["Calendar"]},
      {tag: "ternary-literal", code: "  color: cell.today ? root.theme.mPrimary : '|transparent'", kind: "literal", span: "'transparent'", chain: [], binding: "color"},
      {tag: "non-result", code: "  color: choose('|transparent')", kind: "literal", span: "'transparent'", chain: []},
      {tag: "fallback", code: "  color: cell.color || (fallback ?? '^transparent')", kind: "literal", span: "'transparent'", chain: [], binding: "color"},
      {tag: "number", code: "  width: -12.|5e-2", kind: "literal", span: "-12.5e-2", chain: [], binding: "width"},
      {tag: "call", code: "  text: root.locale.|toString(root.month, 'MMMM yyyy')", kind: "call", span: "root.locale.toString(root.month, 'MMMM yyyy')", chain: ["root", "locale", "toString"], binding: "text"},
      {tag: "inner-call", code: "  value: other(root.|compute())", kind: "call", span: "root.compute()", chain: ["root", "compute"]},
      {tag: "call-result-member", code: "  width: root.compute().|length"},
      {tag: "id", code: "  id: |clock", kind: "id", span: "clock", chain: ["clock"], binding: "id"},
      {tag: "handler-chain", code: "  onClicked: root.|month = Calendar.shiftMonth(root.month, 1)", kind: "chain", span: "root.month", chain: ["root", "month"]},
      {tag: "handler-call", code: "  onClicked: root.|start()", kind: "call", span: "root.start()", chain: ["root", "start"]},
      {tag: "function-chain", code: "  function f() { return root.|month }", kind: "chain", span: "root.month", chain: ["root", "month"]},
      {tag: "function-call", code: "  function f() { return root.|compute() }", kind: "call", span: "root.compute()", chain: ["root", "compute"]},
      {tag: "call-binding", code: "  |model: (Calendar.visibleDays(root.month))", kind: "binding", span: "model", chain: ["model"], binding: "model", resultCall: "Calendar.visibleDays"},
      {tag: "template-interpolation", code: "  text: `f() ${|g()}`", kind: "call", span: "g()", chain: ["g"]},
      {tag: "comment", code: "  color: red // root.|theme"},
      {tag: "operator", code: "  value: root|.theme"},
      {tag: "object-type", code: "  QQ.|Text {}"},
      {tag: "blank", code: "  |  "}
    ];
  }

  function test_partAt(row) {
    const marker = row.code.includes("^") ? row.code.indexOf("^") : row.code.indexOf("|");
    const column = marker + 1;
    const code = row.code.slice(0, marker) + row.code.slice(marker + 1);
    const source = "import QtQuick\r\nItem {\r\n" + code + "\r\n  other: 7\r\n}\r\n";
    const part = Markers.partAt(source, 3, column);
    if (!row.kind) {
      compare(part, null);
      return;
    }
    compare(part.kind, row.kind);
    compare(source.slice(part.start, part.end), row.span);
    compare(part.chain, row.chain);
    compare(part.binding?.name ?? null, row.binding ?? null);
    if (row.type)
      compare(part.binding.type, row.type);
    if (row.resultCall)
      compare(source.slice(part.resultCall.start, part.resultCall.argsStart), row.resultCall);
  }

  function test_ownerTarget_data() {
    return [
      {tag: "member", chain: "root.theme.mSurface", pointed: "mSurface", owner: "root.theme"},
      {tag: "intermediate", chain: "root.theme", pointed: "theme", owner: "root"},
      {tag: "optional", chain: "a?.b.c", pointed: "c", owner: "a?.b"},
      {tag: "first", chain: "root.theme", pointed: "root", owner: null}
    ];
  }

  function test_ownerTarget(row) {
    const text = "Item { color: " + row.chain + " }";
    const part = Markers.partAt(text, 1, text.lastIndexOf(row.pointed) + 1);
    verify(part);
    if (row.owner === null) {
      compare(part.ownerOffset ?? null, null);
      return;
    }
    const owner = Card.targetAt("Panel.qml", text, part.ownerOffset);
    compare(owner?.path, row.owner);
  }

  function test_markSourceIdVisibility() {
    const source = ["import QtQuick", "Item {", "  id: root", "  Item { id: sibling }", "  Repeater {",
      "    model: 1", "    delegate: Item { id: cell }", "  }", "}"].join("\n");
    const marked = Markers.markSource(source, "Panel.qml");
    compare(marked.text.split("\n").length, 9);
    const item = Qt.createQmlObject(marked.text, this) as Item;
    const resolveId = "__pgId";
    compare(item[resolveId]("root"), item);
    const sibling = item[resolveId]("sibling");
    compare(sibling.__pgLoc, "Panel.qml:4");
    compare(sibling.__pgId("root"), item);
    compare(item[resolveId]("unknown"), undefined);
    const cell = item.children.find(child => child.__pgLoc === "Panel.qml:7");
    verify(cell);
    compare(cell.__pgId("cell"), cell);
    compare(cell.__pgId("sibling"), sibling);
    let missing = false;
    try {
      item[resolveId]("cell");
    } catch (error) {
      missing = error instanceof ReferenceError;
    }
    verify(missing);
    item.destroy();
  }

  function test_sourceIds() {
    const source = "Item { id: name; property var data: ({id: unrelated}); Item { id: child } }";
    const tokens = Markers.sourceTokens(source);
    compare(Markers.sourceIds(tokens, Markers.objectDeclarations(source, tokens)), ["name", "child"]);
    verify(Markers.markSource(source, "Panel.qml").text.includes('switch (name_) { case "name": return name;'));
  }

  function test_declarationKeyOnOneLine() {
    const source = 'import QtQuick\nItem { Item { function total() { return 5 } } Item { property int count: 0; function total() { count += 1 } } }';
    const declarations = Markers.objectDeclarations(source);
    const keys = declarations.map(row => Markers.declarationKey("Panel.qml", row.typeLine, row.typeColumn));
    compare(keys, ["Panel.qml:2:1", "Panel.qml:2:8", "Panel.qml:2:47"]);
    const fixture = Qt.createQmlObject(Markers.markSource(source, "Panel.qml").text, this, "SameLine.qml") as Item;
    try {
      compare(fixture.children[0]["__pgLoc"], "Panel.qml:2");
      compare(fixture.children[1]["__pgLoc"], "Panel.qml:2");
      compare(fixture.children[0]["__pgDeclaration"], keys[1]);
      compare(fixture.children[1]["__pgDeclaration"], keys[2]);
      compare(fixture.children[1]["count"], 0);
    } finally {
      fixture.destroy();
    }
  }

  function test_declarationKeyQualifiedInlineAndRepeated() {
    const source = '\uFEFFimport QtQuick as Q\r\nQ.Item { /*🌱*/ component Nested: Q.Item { function value() { return 2 } } Q.Repeater { model: 2; delegate: Nested {} } }';
    const declarations = Markers.objectDeclarations(source);
    compare(declarations[1].typeColumn, 35);
    compare(declarations[1].typeLine, 2);
    const fixture = Qt.createQmlObject(Markers.markSource(source, "Panel.qml").text, this, "Inline.qml") as Item;
    try {
      const repeater = fixture.children[2] as Repeater;
      const key = Markers.declarationKey("Panel.qml", 2, declarations[3].typeColumn);
      const location = "__pgLoc";
      const declaration = "__pgDeclaration";
      compare(repeater.itemAt(0)[declaration], key);
      compare(repeater.itemAt(1)[declaration], key);
      compare(repeater.itemAt(0)[location], "Panel.qml:2");
    } finally {
      fixture.destroy();
    }
    const firstLine = Markers.objectDeclarations("\uFEFFItem {\r Item {} }");
    compare(firstLine[0].typeColumn, 1);
    compare(firstLine[1].typeLine, 2);
    compare(firstLine[1].typeColumn, 2);
  }

  function test_tokenStructure() {
    const tokens = Markers.sourceTokens("a({b: [c]})");
    const structure = Markers.tokenStructure(tokens);
    compare(structure.close.get(1), 9);
    compare(structure.close.get(2), 8);
    compare(structure.parent[6], 5);
  }

  function test_memberStart() {
    const tokens = Markers.sourceTokens("layout?.workArea.width");
    compare(Markers.memberStart(tokens, 4), 0);
    compare(Markers.memberStart(Markers.sourceTokens("root.read().width"), 6), -1);
  }

  function test_qmlBindingAt() {
    const tokens = Markers.sourceTokens("Item { property color color: 'red'; width: 3 }");
    const binding = Markers.qmlBindingAt(tokens, Markers.tokenStructure(tokens), 1, 6);
    compare(binding.name, "color");
    compare(binding.type, "color");
    compare(tokens[binding.rhsEnd].value, ";");
  }

  function test_literalIsResult() {
    const tokens = Markers.sourceTokens("ok ? 'red' : (fallback ?? 'blue')");
    const {close} = Markers.tokenStructure(tokens);
    verify(Markers.literalIsResult(tokens, close, 0, tokens.length, 2, 3));
    verify(Markers.literalIsResult(tokens, close, 0, tokens.length, 7, 8));
    verify(!Markers.literalIsResult(tokens, close, 0, tokens.length, 0, 1));
  }

  function test_declarationsAndLookup() {
    const text = ["import QtQuick as Q", "Q.Item", "{", "  anchors { fill: parent }",
      '  property string quote: "Rectangle { } \\""', "  // Item { }", "  /* Text {",
      "  } */", '  property var re: /[{}] Text {/', '  property string template: `Rectangle { ${`Label { ${3}}`} }`',
      "  function f() {", "    const Foo = {}; if (Foo) { return { Bar: 1 }; }", "  }",
      "  component Tile: Q.Rectangle {", "    Q.Text {}", "  }", "  ListModel {", "    ListElement { text: 'a' }",
      "  }", "  Component {", "    Q.Repeater {", "      delegate: Q.Text {", "        text: index", "      }", "    }", "  }",
      "  Behavior on x { NumberAnimation {} }", "}", ""].join("\n");
    const expected = [["Item", 2, 28, true], ["Rectangle", 14, 16, true], ["Text", 15, 15, true],
      ["ListModel", 17, 19, true], ["ListElement", 18, 18, false], ["Component", 20, 26, false],
      ["Repeater", 21, 25, true], ["Text", 22, 24, true], ["Behavior", 27, 27, true], ["NumberAnimation", 27, 27, true]];
    compare(Markers.objectDeclarations(text).map(row => [row.type, row.line, row.endLine, row.markable]), expected);
    compare(Markers.declarationAt(text, 1), null);
    compare(Markers.declarationAt(text, 2).type, "Item");
    compare(Markers.declarationAt(text, 4).line, 2);
    compare(Markers.declarationAt(text, 12).line, 2);
    compare(Markers.declarationAt(text, 18), null);
    compare(Markers.declarationAt(text, 20), null);
    compare(Markers.declarationAt(text, 23).line, 22);
    compare(Markers.declarationAt(text, 29), null);
  }

  function test_markSourcePreservesLinesAndSkipsWrappers() {
    const file = 'sub/Ti"le.qml';
    const text = "\ufeffimport QtQuick\r\nItem {\r\n  Component {\r\n    Text {}\r\n  }\r\n  ListModel {\r\n    ListElement {}\r\n  }\r\n}\r\n";
    const expected = text.replace("Item {", 'Item { property string __pgLoc: "sub/Ti\\"le.qml:2"; readonly property string __pgDeclaration: "sub/Ti\\"le.qml:2:1";')
      .replace("Text {", 'Text { property string __pgLoc: "sub/Ti\\"le.qml:4"; readonly property string __pgDeclaration: "sub/Ti\\"le.qml:4:5";')
      .replace("ListModel {", 'ListModel { property string __pgLoc: "sub/Ti\\"le.qml:6"; readonly property string __pgDeclaration: "sub/Ti\\"le.qml:6:3";');
    const marked = Markers.markSource(text, file);
    const emptyResolver = ' function __pgId(name) { switch (name) {  } } '
      + 'readonly property var __pgCalls: ({}); function __pgCall(key, value) { __pgCalls[key] = value; __pgCalls["!" + key] = true; return value } '
      + 'function __pgOptional(value, branch) { return value === null || value === void 0 ? void 0 : branch(value) } ';
    compare(marked.text.split(emptyResolver).length, 4);
    compare(marked.text.split(emptyResolver).join(""), expected);
    compare(Object.keys(marked.lines), ["2", "4", "6"]);
    compare(marked.lines[4][0].column, 11);
  }

  function test_unsafeOrPartialSource() {
    const ownProperty = 'Item { property string __pgLoc: "original" }';
    compare(Markers.markSource(ownProperty, "Panel.qml").text, ownProperty);
    const ownMethod = "Item { function __pgId() {} }";
    compare(Markers.markSource(ownMethod, "Panel.qml").text, ownMethod);
    compare(Markers.markSource('Item { /* broken', "Panel.qml").text, 'Item { /* broken');
    compare(Markers.declarationAt('Item {\n  Rectangle {\n', 3).line, 2);
    const partial = 'Item {\n  .Rectangle {}\n}';
    compare(Markers.markSource(partial, "Panel.qml").text, partial);
  }

  function test_draftMarksToServingSource() {
    const file = "Panel.qml";
    const draft = "import QtQuick\r\nItem {\r\n  id: draft\r\n  property var sample: draft?.toString() // caf\u00e9\r\n}\r\n";
    const serving = 'import QtQuick\r\nItem { property string __pgLoc: "Panel.qml:2"; readonly property string __pgDeclaration: "Panel.qml:2:1"; '
      + 'function __pgId(name) { switch (name) { case "draft": return draft; } } '
      + 'readonly property var __pgCalls: ({"Panel.qml:4:24:4:39": null, "!Panel.qml:4:24:4:39": false}); '
      + 'function __pgCall(key, value) { __pgCalls[key] = value; __pgCalls["!" + key] = true; return value } '
      + 'function __pgOptional(value, branch) { return value === null || value === void 0 ? void 0 : branch(value) } '
      + '\r\n  id: draft\r\n  property var sample: __pgOptional(draft, __pgReceiver => __pgCall("Panel.qml:4:24:4:39", __pgReceiver?.toString())) // caf\u00e9\r\n}\r\n';
    compare(Preview.markSources({[file]: draft}).changes[file], serving);
  }

  function test_inlineEnumIsNotAnObject() {
    const raw = 'import QtQuick\nItem {\n  enum Status { Idle, Busy }\n  Rectangle {}\n}';
    compare(Markers.objectDeclarations(raw).map(row => row.type), ["Item", "Rectangle"]);
    const marked = Markers.markSource(raw, "Panel.qml").text;
    verify(marked.includes('enum Status { Idle, Busy }'));
    verify(marked.includes('Item { property string __pgLoc: "Panel.qml:2";'));
    verify(marked.includes('Rectangle { property string __pgLoc: "Panel.qml:4";'));
    const item = Qt.createQmlObject(marked, this);
    verify(item);
    item.destroy();
  }

  function test_unmarkColumn() {
    const text = 'Item { Item { property string symbol: "\ud83c\udf20"; Broken {} } }';
    const {text: markedText, lines} = Markers.markSource(text, "Panel.qml");
    compare(lines[1].length, 3);
    compare(Markers.unmarkColumn(lines[1], markedText.indexOf("Broken") + 1), text.indexOf("Broken") + 1);
    compare(Markers.unmarkColumn(lines[1], markedText.indexOf("__pgLoc") + 1), text.indexOf("{") + 2);
    compare(Markers.unmarkColumn(lines[1], 4), 4);
    compare(Markers.unmarkColumn(lines[22], 17), 17);
  }

  function test_sourcesAndFeedbackAreRevisionScoped() {
    compare(Preview.admittedSources({panel: {admitted: true, sources: ["Panel.qml", "Tile.qml"]},
      desktop: {admitted: true, sources: ["Desktop.qml", "Tile.qml"]},
      main: {admitted: false, sources: ["Main.qml"]}}), ["Panel.qml", "Tile.qml", "Desktop.qml"]);
    const text = "Item { broken: 1 }";
    const marked = Preview.markSources({"Panel.qml": text});
    const staged = {generation: 2, columns: marked.columns};
    const error = {relativeFile: "Panel.qml", line: 1, column: marked.changes["Panel.qml"].indexOf("broken") + 1};
    const state = {generation: 1, status: "failed", errors: [error]};
    compare(Preview.feedback(staged, [state]), null);
    state.generation = 2;
    compare(Preview.feedback(staged, [state]).errors[0].column, text.indexOf("broken") + 1);
    verify(error.column > text.indexOf("broken") + 1);
    const unchanged = {relativeFile: "Other.qml", line: 1, column: 1};
    verify(Preview.remapDiagnostic(marked.columns, unchanged) === unchanged);
  }
}
