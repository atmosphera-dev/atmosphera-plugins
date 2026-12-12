import QtQuick
import QtTest
import "../editor/ValueLiterals.js" as Values

TestCase {
  id: fixture
  name: "ValueLiterals"

  readonly property var safe: ({reflectionSafe: true})
  property url sampleUrl: "file:///lesson/Panel.qml"
  property url copiedUrl: "file:///lesson/image%20one.png"
  property font sampleFont: Qt.font({family: "Inter", pointSize: 13, weight: Font.DemiBold})
  property font pixelFont: Qt.font({family: "Inter", pixelSize: 24, weight: Font.ExtraBold, italic: true, underline: true, capitalization: Font.AllUppercase, letterSpacing: 1.5})
  property font commaFont: Qt.font({family: "Inter, Alternate", pixelSize: 19})
  property int calls: 0

  Item {
    id: brandedItem
    function toString(): string {
      ++fixture.calls;
      return "not the item's type";
    }
  }

  Rectangle { id: rectangle }

  function test_memberPath_data() {
    return [
      {tag: "identifier", path: "root.theme", name: "mSurface", expected: "root.theme.mSurface"},
      {tag: "index", path: "root.items", name: 2, expected: "root.items[2]"},
      {tag: "zero index", path: "cell", name: 0, expected: "cell[0]"},
      {tag: "space in key", path: "obj", name: "odd name", expected: 'obj["odd name"]'},
      {tag: "quoted", path: "root.map", name: 'a"\\\n\t\r', expected: 'root.map["a\\"\\\\\\n\\t\\u000d"]'},
      {tag: "numeric key", path: "root.map", name: "2", expected: 'root.map["2"]'},
      {tag: "null path", path: null, name: "name", expected: null},
      {tag: "empty path", path: "", name: "name", expected: null}
    ];
  }

  function test_memberPath(row) {
    compare(Values.memberPath(row.path, row.name), row.expected);
  }

  function test_scalarLiterals_data() {
    return [
      {tag: "integer", value: 1300, expected: "1300"},
      {tag: "round-trip", value: 43.42857142857143, expected: "43.42857142857143"},
      {tag: "trailing-zeroes", value: 8.12, expected: "8.12"},
      {tag: "small-negative", value: -0.00001, expected: String(-0.00001)},
      {tag: "exponent", value: 1e-7, expected: "1e-7"},
      {tag: "negative-zero", value: -0, expected: "-0"},
      {tag: "nan", value: NaN, expected: "NaN"},
      {tag: "infinite", value: Infinity, expected: "Infinity"},
      {tag: "negative-infinite", value: -Infinity, expected: "-Infinity"},
      {tag: "escaped", value: '‹ " \\ \n\t\r\u0003\u2028', expected: '"‹ \\" \\\\ \\n\\t\\u000d\\u0003\\u2028"'},
      {tag: "true", value: true, expected: "true"},
      {tag: "false", value: false, expected: "false"},
      {tag: "null", value: null, expected: "null"},
      {tag: "undefined", value: undefined, expected: "undefined"}
    ];
  }

  function test_scalarLiterals(row) {
    const copy = Values.literalFor(row.value);
    compare(copy, row.expected);
    if (typeof row.value === "number")
      verify(Object.is(Number(copy), row.value));
  }

  function test_color() {
    const part = {declaredType: "color", native: true};
    compare(Values.literalFor(Qt.rgba(10 / 255, 132 / 255, 1, 1), part), '"#0a84ff"');
    compare(Values.literalFor(Qt.rgba(1, 69 / 255, 58 / 255, 31 / 255), part), '"#1fff453a"');
    compare(Values.literalFor(Qt.rgba(1, 1, 1, 0), part), '"transparent"');
    compare(Values.typeNameOf(Qt.rgba(0, 0, 0, 1), fixture.safe).name, "object");
  }

  function test_types() {
    fixture.calls = 0;
    compare(Values.typeNameOf(3, {declaredType: "int"}), {name: "int", note: ""});
    compare(Values.typeNameOf(3.5), {name: "number", note: ""});
    compare(Values.typeNameOf("0"), {name: "string", note: ""});
    compare(Values.typeNameOf(null), {name: "null", note: ""});
    compare(Values.typeNameOf(undefined), {name: "undefined", note: ""});
    compare(Values.typeNameOf(fixture.test_types), {name: "function", note: ""});
    compare(Values.typeNameOf(undefined, {importedFile: true}), {name: "object", note: "JavaScript file"});
    compare(Values.typeNameOf(new Date(), fixture.safe), {name: "Date", note: ""});
    compare(Values.typeNameOf([], fixture.safe), {name: "Array", note: ""});
    compare(Values.typeNameOf({x: 1, y: 2}, fixture.safe), {name: "object", note: ""});
    compare(Values.typeNameOf(Qt.point(1, 2), fixture.safe).name, "object");
    compare(Values.typeNameOf(Qt.point(1, 2), {declaredType: "point", native: true}).name, "point");
    compare(Values.typeNameOf(Qt.vector2d(1, 2), {declaredType: "vector2d", native: true}).name, "vector2d");
    for (let i = 0; i < 3; i++)
      compare(Values.typeNameOf(brandedItem, {declaredType: "Item", native: true}).name, "Item");
    compare(Values.typeNameOf(rectangle, {native: true}).name, "Rectangle");
    compare(fixture.calls, 0);
  }

  function test_enumValues() {
    const part = {enumLiteral: "Text.AlignHCenter"};
    const rows = Values.enumValuesFor(Text.AlignHCenter, part);
    compare(rows.map(row => row.text), ["Text.AlignLeft", "Text.AlignRight", "Text.AlignHCenter", "Text.AlignJustify"]);
    compare(rows.map(row => row.value), [Text.AlignLeft, Text.AlignRight, Text.AlignHCenter, Text.AlignJustify]);
    compare(rows.map(row => row.current), [false, false, true, false]);
    compare(Values.typeNameOf(Text.AlignHCenter, part), {name: "number", note: "Text.HAlignment"});
    compare(Values.literalFor(Font.DemiBold, {ownerType: "font", propertyName: "weight"}), "Font.DemiBold");
    compare(Values.literalFor(Item.Center, {ownerType: "Item", propertyName: "transformOrigin"}), "Item.Center");
    compare(Values.literalFor(2, {ownerType: "SystemClock", propertyName: "precision"}), "SystemClock.Minutes");
    const unknown = {enumLiteral: "Text.RichText"};
    compare(Values.typeNameOf(Text.RichText, unknown), {name: "number", note: ""});
    compare(Values.literalFor(Text.RichText, unknown), "Text.RichText");
    compare(Values.literalFor(Text.AlignHCenter, {ownerType: "Item", propertyName: "horizontalAlignment"}), "4");
    const flags = {ownerType: "Layout", propertyName: "alignment"};
    compare(Values.typeNameOf(Qt.AlignLeft | Qt.AlignVCenter, flags), {name: "number", note: "Qt.Alignment"});
    compare(Values.enumValuesFor(Qt.AlignLeft | Qt.AlignVCenter, flags), [{text: "Qt.AlignLeft | Qt.AlignVCenter", current: true}]);
    compare(Values.literalFor(512 | Qt.AlignLeft, flags), "513");
  }

  function test_url() {
    fixture.calls = 0;
    const part = {declaredType: "url", native: true};
    compare(Values.typeNameOf(fixture.sampleUrl, part).name, "url");
    compare(Values.literalFor(fixture.sampleUrl, part), '"file:///lesson/Panel.qml"');
    compare(Values.literalFor(fixture.copiedUrl, part), '"file:///lesson/image one.png"');
    const fake = {toString() { ++fixture.calls; return "file:///pretend"; }};
    compare(Values.literalFor(fake, {declaredType: "url", reflectionSafe: true}), null);
    compare(fixture.calls, 0);
  }

  function test_abbreviatedDatePattern() {
    compare(Values.abbreviatedDatePattern("ddd tt HH:mm 'at' tttt 'isn''t' ''ttt''"), "ddd t HH:mm 'at' t 'isn''t' ''t''");
  }

  function test_dateWords() {
    fixture.calls = 0;
    const d = new Date(2026, 11, 1);
    const words = Values.dateWords(d, "en_US", fixture.safe);
    compare(words.long, Qt.locale("en_US").toString(d, "dddd, MMMM d, yyyy h:mm:ss\u202fAp t"));
    compare(words.short, "Tue, Dec 1, 2026");
    compare(words.zone, Qt.locale("en_US").toString(d, "t"));
    const system = Values.dateWords(d, "", fixture.safe);
    verify(system.zone !== "");
    verify(system.long.includes(system.zone) && !system.long.includes(system.zone + "+00:00:01"), system.long);
    Object.defineProperty(d, "toLocaleString", {value: function () { ++fixture.calls; return "not the date"; }});
    compare(Values.dateWords(d, "en_US", fixture.safe), null);
    compare(fixture.calls, 0);
  }

  function test_wholeDate() {
    const expected = [
      [new Date(2026, 11, 1), "new Date(2026, 11, 1)", '"2026-12-01"'],
      [new Date(2026, 11, 9, 14, 2), "new Date(2026, 11, 9, 14, 2)", '"2026-12-09T14:02"'],
      [new Date(2026, 11, 9, 14, 2, 9), "new Date(2026, 11, 9, 14, 2, 9)", '"2026-12-09T14:02:09"'],
      [new Date(2026, 11, 9, 14, 2, 0, 1), "new Date(2026, 11, 9, 14, 2, 0, 1)", '"2026-12-09T14:02:00.001"'],
      [new Date(2026, 11, 9, 14, 2, 5, 1), "new Date(2026, 11, 9, 14, 2, 5, 1)", '"2026-12-09T14:02:05.001"']
    ];
    for (const [date, js, qml] of expected)
      compare(Values.wholeLiteralFor(date, fixture.safe), [{text: js, label: "JavaScript"}, {text: qml, label: "For a date property"}]);
    compare(Values.wholeLiteralFor(new Date(NaN), fixture.safe), []);
    fixture.calls = 0;
    Object.defineProperty(expected[0][0], "getFullYear", {get() { ++fixture.calls; return Date.prototype.getFullYear; }});
    compare(Values.wholeLiteralFor(expected[0][0], fixture.safe), []);
    compare(fixture.calls, 0);
  }

  function test_dateCopyFallback_data() {
    const rows = [];
    for (const year of [0, 99]) {
      const date = new Date(2026, 11, 9, 14, 2, 5, 1);
      date.setFullYear(year);
      rows.push({tag: "year-" + year, date});
    }
    const earlier = new Date(Date.UTC(2026, 10, 1, 8, 30));
    const later = new Date(Date.UTC(2026, 10, 1, 9, 30));
    // Run with TZ=America/Los_Angeles for a repeated local clock time. The
    // same suite can also run on systems without this transition.
    if (earlier.getHours() === 1 && later.getHours() === 1 && earlier.getTimezoneOffset() !== later.getTimezoneOffset()) {
      const component = new Date(2026, 10, 1, 1, 30);
      rows.push({tag: "repeated-time", date: component.getTime() === earlier.getTime() ? later : earlier});
    }
    return rows;
  }

  function test_dateCopyFallback(row) {
    const copy = Values.wholeLiteralFor(row.date, fixture.safe)[0].text;
    compare(copy, `new Date(${row.date.getTime()})`);
  }

  function test_wholeFont() {
    const part = {native: true, declaredType: "font"};
    compare(Values.wholeLiteralFor(fixture.sampleFont, part)[0].text, 'Qt.font({family: "Inter", pointSize: 13, weight: Font.DemiBold})');
    compare(Values.wholeLiteralFor(fixture.pixelFont, part)[0].text, 'Qt.font({family: "Inter", pixelSize: 24, weight: Font.ExtraBold, italic: true, underline: true, capitalization: Font.AllUppercase, letterSpacing: 1.5})');
    compare(Values.wholeLiteralFor(fixture.commaFont, part)[0].text, 'Qt.font({family: "Inter, Alternate", pixelSize: 19})');
  }

  function test_fontSizeFields() {
    const part = {native: true, declaredType: "font"};
    compare(Values.fontSizeFields(fixture.sampleFont, part), {pointSize: 13, pixelSize: -1});
    compare(Values.fontSizeFields(fixture.pixelFont, part), {pointSize: -1, pixelSize: 24});
    compare(Values.fontSizeFields(fixture.commaFont, part), {pointSize: -1, pixelSize: 19});
    compare(Values.fontSizeFields(Qt.point(1, 2), part), null);
    compare(Values.fontSizeFields(fixture.sampleFont, fixture.safe), null);
    fixture.calls = 0;
    const fake = {
      get family() { ++fixture.calls; return "Inter"; },
      toString() { ++fixture.calls; return "Inter,-1,24,5,400"; }
    };
    const untrusted = {declaredType: "font", reflectionSafe: true};
    compare(Values.fontSizeFields(fake, untrusted), null);
    compare(Values.wholeLiteralFor(fake, untrusted), []);
    compare(fixture.calls, 0);
  }

  function test_wholeCoordinates() {
    const examples = [["size", Qt.size(33, 33), "33, 33"], ["point", Qt.point(1, 2), "1, 2"], ["rect", Qt.rect(1, 2, 3, 4), "1, 2, 3, 4"], ["vector2d", Qt.vector2d(1, 2), "1, 2"], ["vector3d", Qt.vector3d(1, 2, 3), "1, 2, 3"], ["vector4d", Qt.vector4d(1, 2, 3, 4), "1, 2, 3, 4"], ["quaternion", Qt.quaternion(1, 2, 3, 4), "1, 2, 3, 4"], ["matrix4x4", Qt.matrix4x4(), "1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1"]];
    for (const [name, value, args] of examples)
      compare(Values.wholeLiteralFor(value, {native: true, declaredType: name}), [{text: "Qt." + name + "(" + args + ")", label: "JavaScript"}]);
    compare(Values.wholeLiteralFor(brandedItem, {native: true, declaredType: "Item"}), []);
  }

  function test_wholeCollections() {
    const list = [1, {name: [true, undefined, null]}, "x"];
    compare(Values.wholeLiteralFor(list, fixture.safe), [{text: '[1, {name: [true, undefined, null]}, "x"]', label: "JavaScript"}]);
    compare(Values.wholeLiteralFor({offset: -1, glyph: "‹", "label-name": "previous-month"}, fixture.safe)[0].text, '{offset: -1, glyph: "‹", "label-name": "previous-month"}');
    compare(Values.wholeLiteralFor(JSON.parse('{"__proto__": 17}'), fixture.safe)[0].text, '{["__proto__"]: 17}');
    compare(Values.wholeLiteralFor(list), []);
    compare(Values.wholeLiteralFor([[[[1]]]], fixture.safe), []);
    compare(Values.wholeLiteralFor([new Date()], fixture.safe), []);
    compare(Values.wholeLiteralFor({method: fixture.test_wholeCollections}, fixture.safe), []);
    compare(Values.wholeLiteralFor(new Array(1), fixture.safe), []);
    const self = [];
    self.push(self);
    compare(Values.wholeLiteralFor(self, fixture.safe), []);
  }

  function test_reflectionGates() {
    fixture.calls = 0;
    const data = {get extra() { ++fixture.calls; return 5; }};
    const tagged = {[Symbol.toStringTag]: "Date"};
    Object.defineProperty(tagged, Symbol.toStringTag, {get() { ++fixture.calls; return "Date"; }});
    const proxy = new Proxy([], {
      get() { ++fixture.calls; },
      ownKeys() { ++fixture.calls; return []; },
      getOwnPropertyDescriptor() { ++fixture.calls; },
      getPrototypeOf() { ++fixture.calls; return null; }
    });
    for (let i = 0; i < 3; i++) {
      compare(Values.wholeLiteralFor(data, fixture.safe), []);
      compare(fixture.calls, 0, "plain data accessor");
      compare(Values.typeNameOf(tagged, fixture.safe).name, "object");
      compare(fixture.calls, 0, "tag accessor");
      compare(Values.typeNameOf(proxy, {reflectionSafe: false}).name, "object");
      compare(fixture.calls, 0, "proxy type lookup");
      compare(Values.wholeLiteralFor(proxy, {reflectionSafe: false}), []);
      compare(fixture.calls, 0, "proxy whole copy");
    }
    compare(fixture.calls, 0);
    compare(Values.ownDataProperty({x: undefined}, "x").value, undefined);
    compare(Values.ownDataProperty(data, "extra"), null);
  }

  function test_typeHint() {
    const hints = {"qt:QtQuick/Item": {text: "A basic visual QML type."}, "shell:Item": {text: "A shell type."}, "js:Object": {text: "Names, each with a value."}};
    compare(Values.typeHint(hints, "qt:QtQuick", "Item").text, "A basic visual QML type.");
    compare(Values.typeHint(hints, "qt:QtQuick.Controls", "Item"), null);
    compare(Values.typeHint(hints, "shell", "Item").text, "A shell type.");
    compare(Values.typeHint(hints, "js", "object").text, "Names, each with a value.");
    compare(Values.typeHint(hints, "qt", "Item"), null);
    compare(Values.typeHint(null, "js", "Date"), null);
  }
}
