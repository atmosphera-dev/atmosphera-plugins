import QtQuick
import QtTest
import "../PreviewInputs.js" as Inputs

TestCase {
  name: "PlaygroundPreviewInputs"

  function placement(output, section, index, kind = "bar", status = "instantiated", entry = "barWidget") {
    return {hostKind: kind, entryPoint: entry, status, placement: {output, section, index}};
  }

  function test_previewPlacement() {
    const other = placement("other", "right", 3);
    const left = placement("active", "left", 1);
    const rows = [placement("active", "left", 0, "playground"), other,
      placement("active", "left", 0, "bar", "loading"), placement("active", "center", 0),
      placement("active", "left", 0, "bar", "instantiated", "panel"),
      placement("active", "left", 2), left, placement("active", "right", 0)];
    verify(Inputs.previewPlacement(rows, "active") === left);
    verify(Inputs.previewPlacement(rows, "missing") === other);
    compare(Inputs.previewPlacement(rows.slice(0, 1), "active"), null);
  }

  function test_legacySettings() {
    const defaults = {secret: "shipped", config: {token: "demo"}, rows: [{token: "first", label: "first"}],
      privateMap: {publicDefaultKey: "demo"}};
    const values = {secret: "saved", absentSecret: "hide", config: {token: "hide", count: 0, unknown: "hide"},
      rows: [{token: "hide", label: "real"}, {token: "hide", label: "extra"}], privateMap: {privateKey: "hide"},
      publicMap: {item: {token: "hide", count: 2}}};
    const descriptor = {version: 1, definitions: {secret: {type: "String", sensitive: true},
      nested: {type: "Record", fields: {token: {ref: "secret"}, count: {type: "Integer"}}}},
      fields: {secret: {ref: "secret"}, absentSecret: {ref: "secret"}, config: {ref: "nested"},
        rows: {type: "List", element: {type: "Record", fields: {token: {ref: "secret"}, label: {type: "String"}}}},
        privateMap: {type: "Map", element: {ref: "secret"}}, publicMap: {type: "Map", element: {ref: "nested"}},
        absentPublic: {type: "String", optional: true}}};
    const result = Inputs.legacySettings(values, {settingsSchema: descriptor, defaultSettings: defaults}, {});
    compare(JSON.parse(JSON.stringify(result)), {secret: "shipped", config: {token: "demo", count: 0},
      rows: [{token: "first", label: "real"}, {label: "extra"}], privateMap: {publicDefaultKey: "demo"},
      publicMap: {item: {count: 2}}});
    verify(Inputs.legacySettings(values, {defaultSettings: defaults}, defaults) === defaults);
    verify(Inputs.legacySettings(values, {settingsSchema: {version: 1, fields: {token: {ref: "missing"}}}}, defaults) === defaults);
  }

  function test_snapshotFallback_data() {
    return [
      {tag: "legacy", enabled: false, calls: [], base: "legacy", bar: "legacy"},
      {tag: "unplaced", selected: false, calls: [null], base: "base", bar: "base"},
      {tag: "placement", calls: ["spot", null], base: "base", bar: "bar"},
      {tag: "bar-only", needsBase: false, calls: ["spot"], base: "default", bar: "bar"},
      {tag: "stale-placement", barStatus: "stale", calls: ["spot", null], base: "base", bar: "base"},
      {tag: "unavailable", barStatus: "unavailable", baseStatus: "unavailable", calls: ["spot", null], base: "default", bar: "default"}
    ];
  }

  function test_snapshotFallback(row) {
    const calls = [];
    let result;
    let legacy = false;
    function request(spot, deliver) {
      calls.push(spot);
      deliver(spot ? {status: row.barStatus ?? "ok", settings: {value: "bar"}}
        : {status: row.baseStatus ?? "ok", settings: {value: "base"}});
    }
    function oldReader() {
      legacy = true;
      return {value: "legacy"};
    }
    Inputs.snapshotSettings(row.enabled === false ? null : request, row.selected === false ? null : "spot",
      row.needsBase !== false, oldReader, {value: "default"}).then(value => { result = value; });
    tryVerify(() => result !== undefined);
    compare(calls, row.calls);
    compare(legacy, row.enabled === false);
    compare(result.base.value, row.base);
    compare(result.bar.value, row.bar);
  }

  function test_successfulEmptySettingsNotDefaults() {
    let result;
    Inputs.snapshotSettings((spot, deliver) => deliver({status: "ok", settings: {}}), null, true,
      () => fail("used legacy"), {sample: "default"}).then(value => { result = value; });
    tryVerify(() => result !== undefined);
    compare(Object.keys(result.bar), []);
  }

  function test_flattenTranslations() {
    const fallback = {view: {title: "fallback", note: "note", subtitle: "English"}, "count.one": "one", count: {other: "many"}};
    const primary = {"view.title": "literal", view: {title: "nested", subtitle: 3}, "count.one": "single", array: ["ignore"]};
    const result = Inputs.flattenTranslations(primary, fallback);
    compare(JSON.parse(JSON.stringify(result)), {"view.title": "nested", "view.note": "note",
      "view.subtitle": "English", "count.one": "single", "count.other": "many"});
  }

  function test_translationSnapshot() {
    const calls = [];
    const target = {language: "de", primary: {calendar: "Kalender"}, fallback: {englishOnly: "English"}};
    function read(code) {
      calls.push(code);
      return code === "en" ? target.fallback : null;
    }
    let result;
    Promise.all([Inputs.translationSnapshot("de", target, read), Inputs.translationSnapshot("fr", target, read),
      Inputs.translationSnapshot("fr", null, read)]).then(values => { result = values; });
    tryVerify(() => result !== undefined);
    compare(calls, ["fr", "en"]);
    compare(result[0].calendar, "Kalender");
    compare(result[0].englishOnly, "English");
    compare(result[1], null);
    compare(result[2].englishOnly, "English");
  }

  function test_laneMetrics_data() {
    return [
      {tag: "new-top", known: true, edge: "top", actual: "top", modern: true, argument: "top"},
      {tag: "new-left", known: true, edge: "left", actual: "top", modern: true, argument: "left"},
      {tag: "legacy-top", known: true, edge: "bottom", actual: "top"},
      {tag: "legacy-left", known: true, edge: "right", actual: "left"},
      {tag: "legacy-unmatched", known: true, edge: "left", actual: "top", fallback: 66},
      {tag: "legacy-none-top", known: true, edge: "top", actual: "none", fallback: 62},
      {tag: "legacy-none-bottom", known: true, edge: "bottom", actual: "none", fallback: 62},
      {tag: "legacy-none-left", known: true, edge: "left", actual: "none", fallback: 66},
      {tag: "legacy-none-right", known: true, edge: "right", actual: "none", fallback: 66},
      {tag: "unknown-screen", known: false, edge: "top", modern: true, fallback: 62}
    ];
  }

  function test_laneMetrics(row) {
    const calls = [];
    function getter(result) {
      return function metric(output, edge) {
        calls.push([output, edge, arguments.length]);
        return result;
      };
    }
    const theme = {supportsBarMetricsForEdge: row.modern === true, uiScaleRatio: 2, fontSizeS: 12,
      getBarHeightForScreen: getter(31), getCapsuleHeightForScreen: getter(25), getBarFontSizeForScreen: getter(9.92)};
    const result = Inputs.laneMetrics(theme, row.known ? "known" : "", row.edge, row.actual);
    if (row.fallback) {
      compare(calls, []);
      compare(result, {barHeight: row.fallback, capsuleHeight: row.fallback, barFontSize: 12});
    } else {
      compare(calls.length, 3);
      for (const call of calls)
        compare(call, ["known", row.argument, row.modern ? 2 : 1]);
      compare(result, {barHeight: 31, capsuleHeight: 25, barFontSize: 9.92});
    }
  }

  function test_laneHostLayout_data() {
    return [
      {tag: "top-with-outline", edge: "top", placement: {showCapsule: true, showOutline: true}, width: 550,
        extra: {showCapsule: true, showOutline: true, capsuleBorderWidth: 2}},
      {tag: "bottom-fill-only", edge: "bottom", placement: {showCapsule: true, showOutline: false}, width: 550,
        extra: {showCapsule: true, showOutline: false}},
      {tag: "left-outline-only", edge: "left", placement: {showCapsule: false, showOutline: true}, width: 420,
        extra: {showCapsule: false, showOutline: true, capsuleBorderWidth: 2}},
      {tag: "right-hidden", edge: "right", placement: {edge: "none", showCapsule: false, showOutline: false}, width: 420,
        extra: {showCapsule: false, showOutline: false}},
      {tag: "legacy-top", edge: "top", placement: {edge: "top", thickness: 32}, width: 400, extra: {}},
      {tag: "legacy-right", edge: "right", placement: {edge: "top", thickness: 32}, width: 330, extra: {}},
      {tag: "partial-facts", edge: "bottom", placement: {showCapsule: true}, width: 400, extra: {}},
      {tag: "no-output", edge: "left", placement: null, width: 330, extra: {}}
    ];
  }

  function test_laneHostLayout(row) {
    const metrics = {barHeight: 32, capsuleHeight: 26, barFontSize: 10};
    const layout = Inputs.laneHostLayout(row.edge, metrics, row.placement, Qt.rect(0, 0, 550, 420),
      Qt.rect(0, 0, 400, 330), {capsuleBorderWidth: 2});
    compare(layout, Object.assign({barPosition: row.edge, availableWidth: row.width}, metrics, row.extra));
  }
}
