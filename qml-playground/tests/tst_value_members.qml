import QtQuick
import QtTest
import "../editor/ValueLiterals.js" as Values

TestCase {
  id: fixture
  name: "ValueMembers"

  readonly property var safe: ({reflectionSafe: true})
  property int calls: 0

  Item {
    id: lesson
    property date day: new Date(2026, 11, 1)
    property int a: 2
    property int b: 3
    property int count: 0
    property var undecided: total
    signal dismissed()
    function total(): int { return a + b; }
    function bump(): void { ++count; }
    function scaled(f): int { return a * f; }
    function stamp(): int { return ++fixture.calls; }
    function toString(): string { ++fixture.calls; return "not the type"; }
  }

  function test_methodState() {
    compare(Values.methodState("reads", 0), "run");
    compare(Values.methodState("reads", 1), "needsArgs");
    compare(Values.methodState("changes", 1), "sideEffects");
    compare(Values.methodState(undefined, 0), "unchecked");
  }

  function test_dateMembersAndVisibility() {
    const date = new Date(2026, 11, 1);
    const rows = Values.membersOf(date, "Date", fixture.safe);
    compare(rows.stored, date.getTime());
    compare(rows.properties, []);
    compare(rows.methods.slice(0, 3).map(row => row.name), ["getFullYear", "getMonth", "getDate"]);
    verify(rows.methods.some(row => row.name === "setMonth" && row.state === "sideEffects"));
    const initial = Values.safeResults(date, "Date", rows.methods, ["getMonth"], fixture.safe);
    compare(Object.keys(initial), ["getMonth"]);
    compare(initial.getMonth, {state: "result", value: 11});
    compare(Object.keys(Values.safeResults(date, "Date", rows.methods, [], fixture.safe)), []);
    compare(Values.runReader(new Date(NaN), "toISOString", "Date", fixture.safe), {state: "error"});
    fixture.calls = 0;
    Object.defineProperty(date, "getMonth", {get() { ++fixture.calls; return Date.prototype.getMonth; }});
    const replaced = Values.safeResults(date, "Date", rows.methods, ["getMonth"], fixture.safe);
    compare(Object.keys(replaced), ["getMonth"]);
    compare(replaced.getMonth, {state: "unchecked"});
    compare(fixture.calls, 0);
  }

  function test_arrayMembersAndResults() {
    const list = [1, {name: "blue"}, [true, null]];
    const rows = Values.membersOf(list, "Array", fixture.safe);
    compare(rows.properties.map(row => row.name), ["length", "[0]", "[1]", "[2]"]);
    compare(rows.properties[0].value, 3);
    compare(Values.runReader(list, "join", "Array", fixture.safe), {state: "result", value: "1,[object Object],true,"});
    compare(Values.runReader(list, "toString", "Array", fixture.safe), {state: "result", value: "1,[object Object],true,"});
    compare(Values.runReader([new Date()], "join", "Array", fixture.safe), {state: "unchecked"});
    compare(Values.runReader([1], "push", "Array", fixture.safe), {state: "unchecked"});
    compare(Values.runReader(list, "join", "Array", {reflectionSafe: false}), {state: "unchecked"});
  }

  function test_qmlMembers() {
    const source = {
      native: true, nativeType: "Item", declaredType: "Item", properties: ["day", "a", "b", "count", "undecided"],
      propertyFacts: {day: {passive: true}, a: {passive: true}, b: {passive: true}, count: {passive: true}, undecided: {passive: true}},
      methods: [{name: "total", effect: "reads", params: [], receiverProven: true}, {name: "bump", effect: "changes", params: []},
        {name: "scaled", effect: "reads", params: ["f"]}, {name: "stamp", params: []}, {name: "toString", params: []}],
      signals: ["dismissed"]
    };
    lesson.count = 0;
    fixture.calls = 0;
    for (let i = 0; i < 3; ++i) {
      const rows = Values.membersOf(lesson, "Item", source);
      compare(rows.properties.slice(0, 8).map(row => row.name), ["x", "y", "width", "height", "visible", "opacity", "day", "a"]);
      verify(!rows.properties.some(row => row.name === "objectName"));
      verify(Values.membersOf(lesson, "Item", Object.assign({panel: true}, source)).properties.some(row => row.name === "objectName"));
      verify(!rows.methods.some(row => ["dismissed", "countChanged"].includes(row.name)));
      compare(rows.methods.find(row => row.name === "forceActiveFocus").state, "sideEffects");
      compare(rows.methods.find(row => row.name === "mapToItem").state, "needsArgs");
      const shown = ["total", "bump", "scaled", "stamp", "toString", "undecided"];
      compare(shown.map(name => rows.methods.find(row => row.name === name).state), ["run", "sideEffects", "needsArgs", "unchecked", "unchecked", "unchecked"]);
      const results = Values.safeResults(lesson, "Item", rows.methods, shown, source);
      compare(Object.keys(results), ["total"]);
      compare(results.total, {state: "result", value: 5});
    }
    compare(lesson.count, 0);
    compare(fixture.calls, 0);
  }

  function test_descriptorMemberReads() {
    fixture.calls = 0;
    const item = {value: 42, get effect() { return ++fixture.calls; }};
    for (let i = 0; i < 3; ++i) {
      const rows = Values.membersOf(item, "object", fixture.safe);
      compare(rows.properties[0].value, 42);
      compare(rows.properties[1].state, "unchecked");
      compare(Values.membersOf(item, "object", {reflectionSafe: false}).state, "unchecked");
    }
    compare(fixture.calls, 0);
    const fromJs = Values.membersOf(undefined, "object", {importedFile: true, methods: [{name: "words", params: ["a", "b"]}]});
    compare(fromJs.properties, []);
    compare(fromJs.methods[0].signature, "words(a, b)");
  }

  function test_fontAndLocaleMembers() {
    const font = Qt.font({pointSize: 13});
    const rows = Values.membersOf(font, "font", {declaredType: "font", native: true});
    compare(rows.properties.slice(0, 6).map(row => row.name), ["family", "pointSize", "pixelSize", "weight", "italic", "underline"]);
    compare(rows.properties[2].value, -1);
    compare(rows.properties[2].aside, "not set");
    compare(rows.methods, []);
    const locale = Values.membersOf(Qt.locale(), "Locale", {declaredType: "Locale", native: true});
    verify(locale.properties.some(row => row.name === "name"));
    const note = locale.methods.find(row => row.name === "toString");
    compare(note.state, "needsArgs");
    compare(note.signature, "toString(date, format)");
  }

  function test_orderAndPaths() {
    const rows = ["_private", "later", "x", "early", "y"].map(name => ({name}));
    compare(Values.orderMembers(rows, ["x", "y"], ["early"]).map(row => row.name), ["x", "y", "early", "later", "_private"]);
    compare(Values.methodSignature("mapToItem", ["item", "x", "y"]), "mapToItem(item, x, y)");
    compare(Values.callLiteral("cell", "mapToItem", ["item", "x", "y"]), "cell.mapToItem(item, x, y)");
    compare(Values.callLiteral("data[0]", "other-name", []), 'data[0]["other-name"]()');
  }

  function test_filterMembers() {
    const rows = [{name: "name"}, {name: "metrics", children: [{name: "fontSize"}, {name: "width"}]}, {name: "fontFamily"}];
    const found = Values.filterMembers(rows, "FONT");
    compare(found.rows.map(row => row.name), ["metrics", "fontFamily"]);
    compare(found.rows[0].children.map(row => row.name), ["fontSize"]);
    compare(found.rows[1].match, {start: 0, length: 4});
    compare(found.total, 3);
    compare(Values.filterMembers(rows, "unknown").rows, []);
    compare(Values.filterMembers(rows, "").rows, rows);
  }

  function test_chainAndRepeats() {
    const first = {next: {title: "first"}};
    const step = () => ({reflectionSafe: true});
    compare(Values.readChain(first, ["next", "title"], step, fixture.safe).value, "first");
    compare(Values.readChain(first, ["other", "title"], step, fixture.safe), {state: "missing"});
    compare(Values.readChain({next: null}, ["next", "title"], step, fixture.safe).value, undefined);
    compare(Values.readChain(first, ["next", "title"], step, {}).state, "unchecked");
    compare(Values.readChain(lesson, ["a"], step, {native: true, propertyFacts: {a: {passive: true}}}).value, 2);
    fixture.calls = 0;
    compare(Values.readChain({get next() { return ++fixture.calls; }}, ["next"], step, fixture.safe).state, "unchecked");
    compare(fixture.calls, 0);
    compare(Values.repeatedValue([undefined, undefined]), {value: undefined, varies: false});
    compare(Values.repeatedValue([NaN, NaN]).varies, false);
    compare(Values.repeatedValue([first, first]).varies, false);
    compare(Values.repeatedValue([first, {next: first.next}]).varies, true);
    compare(Values.repeatedValue([]), null);
  }
}
