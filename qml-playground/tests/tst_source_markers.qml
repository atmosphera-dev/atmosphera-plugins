import QtQuick
import QtTest
import "../editor/SourceMarkers.js" as Markers
import "../Preview.js" as Preview

TestCase {
  name: "SourceMarkers"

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
    const expected = text.replace("Item {", 'Item { property string __pgLoc: "sub/Ti\\"le.qml:2";')
      .replace("Text {", 'Text { property string __pgLoc: "sub/Ti\\"le.qml:4";')
      .replace("ListModel {", 'ListModel { property string __pgLoc: "sub/Ti\\"le.qml:6";');
    const marked = Markers.markSource(text, file);
    compare(marked.text, expected);
    compare(Object.keys(marked.lines), ["2", "4", "6"]);
    compare(marked.lines[4][0].column, 11);
  }

  function test_unsafeOrPartialSource() {
    const ownProperty = 'Item { property string __pgLoc: "original" }';
    compare(Markers.markSource(ownProperty, "Panel.qml").text, ownProperty);
    compare(Markers.markSource('Item { /* broken', "Panel.qml").text, 'Item { /* broken');
    compare(Markers.declarationAt('Item {\n  Rectangle {\n', 3).line, 2);
    const partial = 'Item {\n  .Rectangle {}\n}';
    compare(Markers.markSource(partial, "Panel.qml").text, partial);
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
