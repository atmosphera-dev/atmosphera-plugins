import QtQuick
import QtTest
import "../editor/SourceMarkers.js" as Markers

TestCase {
  id: checks
  name: "PreviewCallRecording"

  function fixture(body, marked) {
    const source = "import QtQuick\nItem {\n" + body + "\n}";
    return Qt.createQmlObject(marked ? Markers.markSource(source, "Probe.qml").text : source, checks, "Probe.qml");
  }

  function calls(item) {
    return item["__pgCalls"];
  }

  function results(item) {
    const store = calls(item);
    return Object.keys(store).filter(key => !key.startsWith("!") && store["!" + key]).map(key => store[key]);
  }

  function test_ordinary() {
    const body = [
      "property int seed: 1",
      "property var state: ({evaluations: 0})",
      "property var receiver: ({ b(x, y) { return { value: this, sum: x + y, next() { return this.sum } } } })",
      "function input() { return ++state.evaluations }",
      "function render() { const a = seed; return receiver.b(...[a, input()]).next() }",
      "property int result: render()",
      "property string label: `value ${receiver.b(2, 4).next()}`",
      "property string ignored: 'receiver.b(90)' // receiver.b(90)",
      "property var date: new Date(2026, 11, 1)",
      "signal tapped()",
      "onTapped: receiver.b(8, 9)"
    ].join("\n");
    const original = fixture(body, false);
    const marked = fixture(body, true);
    try {
      compare(marked.result, original.result);
      compare(marked.state.evaluations, original.state.evaluations);
      compare(marked.label, original.label);
      const records = calls(marked);
      verify(records["Probe.qml:7:44:7:54"].value === marked.receiver);
      verify(results(marked).some(value => value?.sum === 2));
      verify(results(marked).includes(6));
      verify(!results(marked).includes(marked.date));
      const count = results(marked).length;
      marked.tapped();
      compare(results(marked).length, count + 1);
      verify(results(marked).some(value => value?.sum === 17));
      original.seed = marked.seed = 7;
      compare(marked.result, original.result);
      compare(marked.state.evaluations, original.state.evaluations);
      compare(results(marked).length, count + 1);
    } finally {
      original.destroy();
      marked.destroy();
    }
  }

  function test_optionalAndSkipped() {
    const body = [
      "property var a: null",
      "property int count: 0",
      "function input() { return ++count }",
      "function optional() { return [a?.b(input()), a?.b(input()).c] }",
      "function maybe() { return a.b?.() }",
      "function skipped() { return [false && input(), true || input(), 3 ?? input(), true ? 0 : input()] }"
    ].join("\n");
    const original = fixture(body, false);
    const marked = fixture(body, true);
    try {
      compare(marked.optional(), original.optional());
      compare(results(marked), []);
      compare(marked.skipped(), original.skipped());
      compare(results(marked), []);
      const real = function(c) { return {c, receiver: this} };
      original.a = marked.a = {b: real};
      compare(marked.optional(), original.optional());
      compare(marked.count, original.count);
      compare(results(marked).length, 4);
      const records = results(marked);
      original.a = marked.a = null;
      compare(marked.optional(), original.optional());
      compare(results(marked), records);
      original.a = marked.a = {};
      compare(marked.maybe(), original.maybe());
      original.a = marked.a = {b: real};
      compare(marked.maybe(), original.maybe());
    } finally {
      original.destroy();
      marked.destroy();
    }
  }

  function test_throwsRetainLastValue() {
    const marked = fixture("property bool fail: false\nfunction f() { if (fail) throw new Error('test'); return undefined }\nfunction run() { return f() }", true);
    try {
      compare(results(marked), []);
      compare(marked.run(), undefined);
      compare(results(marked), [undefined]);
      marked.fail = true;
      let message;
      try { marked.run() } catch (error) { message = error.message }
      compare(message, "test");
      compare(results(marked), [undefined]);
    } finally {
      marked.destroy();
    }
  }

  function test_optionalAfterCall_data() {
    return [{tag: "adjacent", gap: ""}, {tag: "spaced", gap: " "}];
  }

  function test_optionalAfterCall(row) {
    const body = [
      "property var receiver: null",
      "property int makes: 0",
      "function make() { ++makes; return receiver }",
      "function run() { return make()" + row.gap + "?.value() }",
      "property var witness: ({n: 27, value() { return this.n; }})"
    ].join("\n");
    const original = fixture(body, false);
    let marked;
    try {
      marked = fixture(body, true);
      compare(marked.run(), original.run());
      const store = calls(marked);
      const makeKey = "Probe.qml:6:25:6:29";
      const valueKey = "Probe.qml:6:25:6:" + (38 + row.gap.length);
      compare(store["!" + makeKey], true);
      compare(store[makeKey], null);
      compare(store["!" + valueKey], false);

      const receiver = marked.witness;
      original.receiver = marked.receiver = receiver;
      compare(marked.run(), original.run());
      compare(store[makeKey], receiver);
      compare(store["!" + valueKey], true);
      compare(store[valueKey], 27);
      compare(marked.makes, original.makes);
      compare(marked.makes, 2);
    } finally {
      original.destroy();
      marked?.destroy();
    }
  }

  function test_statementBoundariesAndRegexp() {
    const body = [
      "property int count: 0",
      "function step() { return ++count }",
      "function run() { if (true) /f(abc)/.test('fabc'); return step() }",
      "function asi() { return\nstep() }",
      "function divide() { return Math.max(8, 1) / Math.max(2, 1) }"
    ].join("\n");
    const original = fixture(body, false);
    const marked = fixture(body, true);
    try {
      compare(marked.run(), original.run());
      verify(results(marked).includes(true));
      compare(marked.asi(), original.asi());
      compare(marked.divide(), original.divide());
      compare(marked.count, original.count);
    } finally {
      original.destroy();
      marked.destroy();
    }
  }

  function test_ambiguousSlashLeavesSourceAlone() {
    const body = "function run() { if (true) {} /f()/.test('f'); return 8 }";
    const source = "Item { " + body + " }";
    compare(Markers.markSource(source, "Probe.qml").text, source);
    const marked = fixture(body, true);
    try {
      compare(marked.run(), 8);
      compare(calls(marked), undefined);
    } finally {
      marked.destroy();
    }
  }

  function test_optionalReferenceBoundary() {
    const body = [
      "property var a: ({b() { return { n: 8, c() { return this.n } } }})",
      "function run() { return (a?.b().c)() }",
      "function remove() { const box = { n: 8 }; const a = { b() { return box } }; delete ((a?.b().n)); return box.n }"
    ].join("\n");
    const original = fixture(body, false);
    const marked = fixture(body, true);
    try {
      compare(marked.run(), original.run());
      compare(marked.remove(), original.remove());
    } finally {
      original.destroy();
      marked.destroy();
    }
  }

  function test_callChainsAndColumns() {
    const source = "Item { onTap: a().b( /*🌱*/ c()); next: 7 }";
    const tokens = Markers.sourceTokens(source);
    const chain = Markers.callChains(tokens).find(row => row.calls.length === 2);
    compare(chain.calls.map(site => tokens[site.name].value), ["a", "b"]);
    compare(Markers.callKey(source, "P.qml", tokens, chain.calls[1]), "P.qml:1:15:1:20");
    const part = Markers.partAt(source, 1, 19);
    compare(Markers.callResultKey(source, "P.qml", part), "P.qml:1:15:1:20");
    compare(source.slice(part.start, part.argsStart), "a().b");
    const ranges = Markers.declarationRanges(source, tokens, Markers.objectDeclarations(source, tokens));
    verify(Markers.declarationForOffset(ranges, tokens[chain.start].offset).markable);
    compare(Markers.sourceCallSites(source, tokens, [], ranges.map(row => row.row)).length, 2);
    compare(Markers.recordedCalls(tokens, chain).length, 2);
    verify(!Markers.canGuardChain(tokens, chain));
    compare(Markers.callEdits(source, "P.qml", tokens, chain).length, 4);
    const marked = Markers.markSource(source, "P.qml");
    compare(Markers.unmarkColumn(marked.lines[1], marked.text.indexOf("next") + 1), source.indexOf("next") + 1);
    compare(Markers.unmarkColumn(marked.lines[1], marked.text.indexOf("c(") + 1), source.indexOf("c(") + 1);
    compare(Markers.insertMarkers("a", [{offset: 0, line: 1, column: 1, phase: "marker", order: 0, insert: "x"}]).text, "xa");
    compare(Markers.markSource(source, "NotQml.js").text, source);
    verify(!Markers.canMark(Markers.sourceTokens("Item { property var __pgCalls }"), []));
  }
}
