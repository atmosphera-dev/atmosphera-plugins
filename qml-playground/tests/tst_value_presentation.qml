import QtQuick
import QtTest
import "../editor/CardState.js" as Card
import "../editor/ValuePresentation.js" as View

TestCase {
  name: "ValuePresentation"

  Item { id: nativeItem }

  function test_partOf() {
    const text = "Item { width: root.theme.width }";
    const target = Card.targetAt("Panel.qml", text, text.lastIndexOf("width"));
    const ownerTarget = Card.targetAt("Panel.qml", text, text.indexOf("theme"));
    const read = {state: "value", value: 42, part: {declaredType: "int"}};
    const ownerRead = {state: "value", value: {width: 42, height: 14}, part: {reflectionSafe: true}};
    const options = {ownerTarget, ownerRead};
    const model = View.present(read, target, options);
    const partOf = model.rows[0];
    compare(partOf.name, "Part of");
    compare(partOf.text, "root.theme");
    compare(partOf.type, "object");
    compare(partOf.count, 2);
    compare(partOf.detailsTarget, ownerTarget);
    const panelModel = View.present(ownerRead, ownerTarget, {panel: true});
    compare(partOf.memberKey, panelModel.rows.find(row => row.name === "width").key);
    compare(String(partOf.count), panelModel.rows.find(row => row.name === "Properties").count);
    const object = {state: "value", value: {x: 42}, part: {reflectionSafe: true,
      declaration: {file: "Panel.qml", line: 2}, typeFile: "Theme.qml"}};
    compare(View.present(object, target, options).rows.slice(0, 3).map(row => row.name), ["Declared in", "Type from", "Part of"]);
  }

  function test_partOfExcluded() {
    const text = "Item { width: owner.width }";
    const target = Card.targetAt("Panel.qml", text, text.lastIndexOf("width"));
    const ownerTarget = Card.targetAt("Panel.qml", text, text.indexOf("owner"));
    const read = {state: "value", value: 42};
    const facts = {reflectionSafe: true};
    const proven = {state: "value", value: {width: 42}, part: facts};
    for (const options of [{}, {ownerTarget, ownerRead: {state: "unchecked"}}, {ownerTarget, ownerRead: {state: "value", value: {width: 42}}},
      {ownerTarget, ownerRead: Object.assign({}, proven, {part: {reflectionSafe: true, importedFile: "script.js"}})},
      {ownerTarget, ownerRead: Object.assign({}, proven, {value: {height: 42}})},
      {ownerTarget, ownerRead: proven, panel: true}]) {
      verify(!View.present(read, target, options).rows.some(row => row.name === "Part of"));
    }
  }

  function test_targetAt() {
    const text = 'Item {\n  color: root.theme.mPrimary\n  text: root.locale.toString(date)\n}';
    const offset = text.indexOf("mPrimary") + 2;
    const target = Card.targetAt("Panel.qml", text, offset);
    compare(target.path, "root.theme.mPrimary");
    compare(target.location, "Panel.qml:1");
    verify(Card.samePart(target, Card.targetAt("Panel.qml", text, offset + 1)));
    verify(!Card.samePart(target, Card.targetAt("Panel.qml", text, text.indexOf("theme"))));
    compare(Card.targetAt("Panel.qml", text, text.indexOf("toString")).path, "root.locale.toString(...)");
    const optional = "Item { onClicked: root?.start(42) }";
    compare(Card.targetAt("Panel.qml", optional, optional.indexOf("start")).path, "root?.start(...)");
    compare(Card.targetAt("Value.js", text, offset), null);
    compare(Card.targetAt("Panel.qml", text, text.length), null);
    verify(!Card.moved(Qt.point(0, 0), Qt.point(2, 1)));
    verify(Card.moved(Qt.point(0, 0), Qt.point(3, 0)));
  }

  function test_recordedCallStates() {
    const target = {path: "Calendar.shiftMonth(...)"};
    const waiting = View.present({state: "notRun"}, target);
    compare(waiting.type, "");
    compare(waiting.rows[0].text, "Hasn't run yet.");
    compare(waiting.rows.length, 1);
    const ran = View.present({state: "value", value: undefined}, target);
    compare(ran.type, "undefined");
    compare(ran.rows[0].copy, "undefined");
    const repeated = View.present({state: "value", value: 2, recordedCall: true, varies: true}, target);
    compare(repeated.rows[1].text, View.repeatedCallNote);
    const string = View.present({state: "value", value: "December 2026"}, target);
    compare(string.path, target.path);
    compare(string.rows[0].copy, '"December 2026"');
  }

  function test_recordedCallCopyPath() {
    const text = 'Item { property var datesResult: dates(11, "month") }';
    const target = Card.targetAt("Panel.qml", text, text.indexOf("dates("));
    const read = {state: "value", value: [new Date(2026, 11, 1)], part: {reflectionSafe: true}, recordedCall: true};
    const member = View.present(read, target).rows.find(row => row.name === "[0]");
    const models = [View.present(read, target, {folds: [member.key]}), View.present(read, target, {panel: true, folds: [member.key]})];
    for (const model of models) {
      compare(model.path, "dates(...)");
      compare(model.rows.find(row => row.name === "getMonth").copy, 'dates(11, "month")[0].getMonth()');
    }
    const unknown = View.present(read, Object.assign({}, target, {expression: null}));
    compare(unknown.rows.find(row => row.kind === "method").copy, null);
  }

  function test_placement() {
    const below = Card.placement(Qt.rect(100, 30, 4, 18), 400, 300, 260, 120, 6, 4, 18, null);
    compare(below.x, 82);
    compare(below.y, 52);
    compare(below.height, 120);
    verify(!below.above);
    const above = Card.placement(Qt.rect(350, 270, 4, 18), 400, 300, 260, 310, 6, 4, 18, null);
    compare(above.x, 134);
    compare(above.y, 6);
    compare(above.room, 260);
    compare(above.y + above.height, 266);
    verify(above.above);
    const grown = Card.placement(Qt.rect(12, 140, 4, 18), 180, 300, 260, 310, 6, 4, 18, true);
    compare(grown.x, 6);
    compare(grown.width, 168);
    verify(grown.above);
  }

  function test_hoverCorridor() {
    const part = Qt.rect(80, 60, 20, 18);
    const down = Card.placement(part, 300, 230, 160, 70, 6, 4, 18, false);
    const up = Card.placement(part, 300, 230, 160, 190, 6, 4, 18, true);
    compare(Card.pointerZone(part, down, Qt.point(90, 65)), "part");
    compare(Card.pointerZone(part, down, Qt.point(90, 80)), "corridor");
    compare(Card.pointerZone(part, up, Qt.point(90, 58)), "corridor");
    compare(Card.pointerZone(part, down, Qt.point(150, 75)), "corridor");
    compare(Card.pointerZone(part, down, Qt.point(150, 61)), "");
    compare(Card.pointerZone(part, down, Qt.point(63, 83)), "card");
    compare(Card.pointerZone(part, up, Qt.point(90, 55)), "card");
    compare(Card.pointerZone(part, up, Qt.point(10, 58)), "");
  }

  function test_closeReceipt() {
    const reason = Card.closeReasons.leftPart;
    compare(Card.closed(reason, true, 40, 10, Card.closeReasons.scroll), {time: 40, reason});
    compare(Card.closed(Card.closeReasons.focus, false, 50, 40, reason), {time: 40, reason});
  }

  function test_plainRowsAndNotes() {
    const bool = View.present({state: "value", value: false, varies: true}, {path: "cell.today"});
    compare(bool.type, "boolean");
    compare(bool.rows.map(row => row.copy ?? row.icon), ["false", "true", "layout-grid"]);
    compare(bool.rows[0].aside, "current");
    const red = View.present({state: "value", value: Qt.rgba(1, 0, 0, 1), part: {declaredType: "color", native: true}}, {path: "color"});
    compare(red.rows[0].copy, '"#ff0000"');
    compare(red.rows[0].swatch, "#ff0000");
    const error = View.present({state: "error", value: false, part: {declaredType: "bool"}}, {path: "cell.today"});
    compare(error.rows.length, 1);
    compare(error.rows[0].icon, "alert-triangle");
    compare(error.rows[0].copy, undefined);
  }

  function test_numberLooksRoundedButCopiesExactly() {
    const target = {path: "n"};
    const value = 0.00001;
    const scalar = View.present({state: "value", value}, target).rows[0];
    const record = View.present({state: "value", value: {small: value}, part: {reflectionSafe: true}}, target);
    const member = record.rows.find(row => row.name === "small");
    for (const row of [scalar, member]) {
      compare(row.text, "0");
      compare(row.copy, String(value));
      compare(Number(row.copy), value);
    }
  }

  function test_detailsKeepsFilterAndNotes() {
    const target = {path: "result"};
    const data = {state: "value", value: {fontSize: 10, size: 4}, part: {reflectionSafe: true}};
    const filtered = View.present(data, target, {panel: true, filter: "font"});
    compare(filtered.rows.filter(row => row.kind === "filter").length, 1);
    compare(filtered.rows.filter(row => row.kind === "member").map(row => row.name), ["fontSize"]);
    verify(!View.present(data, target, {panel: true}).rows.some(row => row.kind === "filter"));
    for (const [value, note] of [[3, View.repeatedCallNote], [data.value, View.repeatedCallNote]]) {
      const repeated = View.present(Object.assign({}, data, {value, varies: true, recordedCall: true}), target, {panel: true});
      compare(repeated.rows.filter(row => row.icon === "layout-grid").map(row => row.text), [note]);
    }
  }

  function test_copyMemberPaths() {
    const value = {month: {foo: 42}, items: ["first"], mSurface: "#202124"};
    let reads = 0;
    Object.defineProperty(value, "lazy", {enumerable: true, get: () => ++reads});
    const read = {state: "value", value, part: {reflectionSafe: true}};
    const target = {path: "root.theme"};
    const top = View.present(read, target).rows;
    const named = (rows, name) => rows.find(row => row.name === name);
    compare(named(top, "mSurface").copyName, "root.theme.mSurface");
    compare(named(top, "mSurface").copy, '"#202124"');
    compare(named(top, "lazy").copyName, "root.theme.lazy");
    compare(named(top, "lazy").text, "not checked");
    for (const panel of [false, true]) {
      const rows = View.present(read, target, {panel, folds: [named(top, "month").key, named(top, "items").key]}).rows;
      compare(named(rows, "foo").copyName, "root.theme.month.foo");
      compare(named(rows, "[0]").copyName, "root.theme.items[0]");
    }
    compare(named(View.present(read, {path: "display", expression: null}).rows, "mSurface").copyName, null);
    compare(reads, 0);
  }

  function test_detailsLargeArray() {
    const length = 150000;
    const value = Array(length).fill(14);
    value[length - 1] = 123;
    const read = {state: "value", value, part: {reflectionSafe: true}};
    const model = View.present(read, {path: "items"}, {panel: true});
    const members = model.rows.filter(row => row.kind === "member");
    compare(members.length, length + 1);
    compare(members[0].name, "length");
    compare(members[length].name, "[" + (length - 1) + "]");
    compare(members[length].copy, "123");
  }

  function test_qtHintsUseTheGeneratedModuleKey() {
    const hints = {
      "qt:QtQuick/Item": {text: "A basic visual QML type."},
      "qt:QtQuick/font": {text: "a font value with the properties of QFont."},
      "shell:Item": {text: "Not the Qt Item."}
    };
    const item = View.present({state: "value", value: nativeItem, hints,
      part: {native: true, declaredType: "Item", origin: "qt:QtQuick"}}, {path: "cell"});
    compare(item.rows[0], {kind: "hint", text: hints["qt:QtQuick/Item"].text});
    const font = View.present({state: "value", value: Qt.font({family: "Sans Serif"}), hints,
      part: {native: true, declaredType: "font"}}, {path: "label.font"});
    compare(font.rows[0], {kind: "hint", text: hints["qt:QtQuick/font"].text});
    const unknown = View.present({state: "value", value: nativeItem, hints,
      part: {native: true, declaredType: "Item"}}, {path: "cell"});
    verify(!unknown.rows.some(row => row.kind === "hint"));
  }

  function test_dateAndVisibleMethods() {
    const read = {state: "value", value: new Date(2026, 11, 1), part: {reflectionSafe: true},
      hints: {"js:Date": {text: "A single moment in time.", stored: "milliseconds since January 1, 1970 (UTC)", methodsNote: "zone ({zone})"}}};
    const target = {path: "root.month"};
    const before = View.present(read, target);
    compare(before.rows[0].text, "A single moment in time.");
    compare(before.rows.find(row => row.kind === "stored").note, read.hints["js:Date"].stored);
    compare(before.rows.find(row => row.kind === "empty").text, "none");
    compare(before.rows.filter(row => row.kind === "method").length, 8);
    const month = before.rows.find(row => row.name === "getMonth");
    compare(month.text, "");
    const after = View.present(read, target, {visibleMethods: [month.key]});
    compare(after.rows.find(row => row.key === month.key).text, "11");
    compare(after.rows.find(row => row.key === month.key).copy, "root.month.getMonth()");
    compare(after.rows.find(row => row.name === "getDate").text, "");
  }

  function test_opaqueAndCycles() {
    let reads = 0;
    const value = new Proxy({}, {get() { ++reads; }, ownKeys() { ++reads; return []; }, getPrototypeOf() { ++reads; return null; }});
    for (let i = 0; i < 3; ++i) {
      const card = View.present({state: "value", value}, {path: "obj"});
      compare(card.rows[0].text, "not checked");
    }
    compare(reads, 0);
    const cycle = {};
    cycle.child = {cycle};
    const read = {state: "value", value: cycle, part: {reflectionSafe: true}};
    const child = View.present(read, {path: "obj"}).rows.find(row => row.name === "child");
    let folds = Card.toggleFold([], child.key, true);
    compare(Card.toggleFold(folds, child.key, true), folds);
    const rows = View.present(read, {path: "obj"}, {folds}).rows;
    const recursive = rows.findIndex(row => row.name === "cycle");
    compare(rows[recursive].text, "(same as above)");
    compare(Card.parentRow(rows, recursive), recursive - 1);
    compare(Card.stepRow(rows, recursive - 1, 1), recursive); // The name is copyable even at a cycle.
    compare(Card.toggleFold(folds, child.key, false), []);
  }

  function test_rowsWithDelimitersKeepSeparateFolds() {
    const read = {state: "value", value: {a: {b: {nested: 1}}, "a:p:b": {direct: 2}}, part: {reflectionSafe: true}};
    const target = {path: "record"};
    const top = View.present(read, target).rows;
    const a = top.find(row => row.name === "a");
    const direct = top.find(row => row.name === "a:p:b");
    const expanded = View.present(read, target, {folds: [a.key, direct.key]}).rows;
    const nested = expanded.find(row => row.name === "b");
    verify(nested.key !== direct.key);
    compare(nested.open, false);
    verify(expanded.some(row => row.name === "direct"));
    verify(!expanded.some(row => row.name === "nested"));
  }

  function test_sourceLocations() {
    const locations = [];
    View.locations(locations, {declaration: {file: "Panel.qml", line: 14}, typeFile: "Services/PluginSurfaceApi.qml", origin: "shell"});
    compare(locations[0].name, "Declared in");
    compare(locations[0].link.line, 14);
    compare(locations[1].name, "Type from");
    verify(locations[1].link.readOnly);
  }
}
