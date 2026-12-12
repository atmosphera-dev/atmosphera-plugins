import QtQuick
import QtTest
import "../editor/Highlight.js" as Highlight

TestCase {
  name: "PlaygroundHighlight"

  function painted(analysis, row) {
    const ids = Highlight.declaredIds(analysis);
    const text = analysis.rows[row].text;
    return Highlight.rowSpans(analysis, row, ids).map(span => [text.slice(span.start, span.end), span.kind]);
  }

  function kindAt(analysis, row, spelling, occurrence) {
    let remaining = occurrence ?? 0;
    for (const [value, kind] of painted(analysis, row)) {
      if (value === spelling && remaining-- === 0)
        return kind;
    }
    fail("Missing token: " + spelling);
  }

  function test_modes() {
    compare(Highlight.modeFor("file.qml"), "qml");
    compare(Highlight.modeFor("dir/base.js"), "js");
    compare(Highlight.modeFor("dir/base.mjs"), "js");
    compare(Highlight.modeFor("FILE.JSON"), "json");
    compare(Highlight.modeFor("file.qml.txt"), "");
    compare(Highlight.analyze("const thing = 42", "").scanned, 0);
  }

  function test_rowOffsets() {
    const first = Highlight.analyze("one\r\ntwo\r\n😀\u2028\nlast\u2029", "js");
    compare(first.rows.map(row => row.text), ["one", "two", "😀", "", "last", ""]);
    compare(first.offsets, [0, 5, 10, 13, 14, 19]);
    const next = Highlight.analyze("one\r\n2\r\n😀\u2028\nlast\u2029", "js", first);
    compare(next.offsets, [0, 5, 8, 11, 12, 17]);
    compare(next.rows[4], first.rows[4]);
  }

  function test_qml() {
    const source = "import QtQuick as QQ\nQQ.Item\n{\n  property int count: later.width\n  property list<Item> stuff\n  property Item other: object as Item\n  visible: later !== laterPart\n  id: later\n  width: 42\n}";
    const data = Highlight.analyze(source, "qml");
    compare(kindAt(data, 0, "QtQuick"), "type");
    compare(kindAt(data, 0, "QQ"), "type");
    compare(kindAt(data, 1, "Item"), "type");
    compare(kindAt(data, 3, "count"), "property");
    compare(kindAt(data, 3, "later"), "id");
    compare(kindAt(data, 4, "Item"), "type");
    compare(kindAt(data, 5, "Item"), "type");
    compare(kindAt(data, 5, "Item", 1), "type");
    compare(kindAt(data, 6, "visible"), "property");
    compare(kindAt(data, 6, "laterPart"), "plain");
    compare(painted(data, 7), [["id", "property"], [":", "operator"], ["later", "id"]]);
    compare(kindAt(data, 8, "42"), "number");
    const renamed = Highlight.analyze(source.replace("id: later", "id: renamed"), "qml", data);
    compare(kindAt(renamed, 3, "later"), "plain");
    compare(kindAt(renamed, 7, "renamed"), "id");
  }

  function test_javascript() {
    const data = Highlight.analyze("switch (x) { case x: break; default: break; }\nlabel: for (;;) break label;\nconst value = choose ? x : { key: true,\n  next /* comment */\n  : 0x1f, 'quoted': false };\nif (value) /[a/]+\\//gi.test(value);\nconst ratio = 12 / 3 / 2;\nlet other = null ?? undefined;", "js");
    compare(kindAt(data, 0, "x", 1), "plain");
    compare(kindAt(data, 0, "case"), "keyword");
    compare(kindAt(data, 1, "label"), "plain");
    compare(kindAt(data, 2, "x"), "plain");
    compare(kindAt(data, 2, "key"), "property");
    compare(kindAt(data, 2, "true"), "keyword");
    compare(kindAt(data, 3, "next"), "property");
    compare(kindAt(data, 3, "/* comment */"), "comment");
    compare(kindAt(data, 4, "0x1f"), "number");
    compare(kindAt(data, 4, "'quoted'"), "string");
    compare(kindAt(data, 5, "/[a/]+\\//gi"), "regex");
    compare(kindAt(data, 6, "/"), "operator");
    compare(kindAt(data, 6, "/", 1), "operator");
    compare(kindAt(data, 7, "null"), "keyword");
    compare(kindAt(data, 7, "undefined"), "keyword");
  }

  function test_jsonc() {
    const data = Highlight.analyze('{ // JSONC\n "ke\\u0079" /* gap */\n : "va\\nlue", "nested": { "pi": 3.14 },\n "array": ["x", null, false] }', "json");
    compare(kindAt(data, 0, "// JSONC"), "comment");
    compare(painted(data, 1), [['"ke', "jsonKey"], ["\\u0079", "escape"], ['"', "jsonKey"], ["/* gap */", "comment"]]);
    compare(kindAt(data, 2, '"va'), "string");
    compare(kindAt(data, 2, '"pi"'), "jsonKey");
    compare(kindAt(data, 2, "3.14"), "number");
    compare(kindAt(data, 3, '"x"'), "string");
  }

  function test_unclosedAndTemplates() {
    const data = Highlight.analyze("const s = 'unfinished\nconst really = true; /* never\nend */ const t = `head\\n${\n  ({ a: `nested ${1}` }).a\n} tail\ncontinues", "js");
    compare(kindAt(data, 0, "'unfinished"), "string");
    compare(kindAt(data, 1, "true"), "keyword");
    compare(kindAt(data, 2, "end */"), "comment");
    compare(kindAt(data, 2, "\\n"), "escape");
    compare(kindAt(data, 2, "${"), "templateDelimiter");
    compare(kindAt(data, 3, "a"), "property");
    compare(kindAt(data, 3, "nested "), "template");
    compare(kindAt(data, 3, "}"), "templateDelimiter");
    compare(kindAt(data, 3, "}", 1), "operator");
    compare(kindAt(data, 4, "}"), "templateDelimiter");
    compare(kindAt(data, 5, "continues"), "template");
    const unclosed = Highlight.analyze("/* unfinished\nconst still = 1;", "js");
    compare(painted(unclosed, 1), [["const still = 1;", "comment"]]);
  }

  function test_suffixConvergence() {
    const text = "Item {\n  id: root\n  width: 10\n" + "  height: 20\n".repeat(1000) + "}";
    const initial = Highlight.analyze(text, "qml");
    const edited = Highlight.analyze(text.replace("10", "11"), "qml", initial);
    compare(edited.scanned, 1);
    verify(edited.rows[500] === initial.rows[500]);
    const comment = Highlight.analyze(text.replace("10", "/*\n  10\n  */"), "qml", initial);
    verify(comment.scanned <= 4);
    verify(comment.rows[502] === initial.rows[500]);
  }

  function test_randomEdits_data() {
    return [{tag: "qml", text: "Item {\n id: root\n property Item thing\n width: root.width\n}"},
      {tag: "js", text: "const x = `a ${`nested ${1}`}`;\nif (x) /a/.test(x);\nconst d = 4 / 2;"},
      {tag: "json", text: '{"a": true,\n "array": ["x", "y"],\n "value": 1}'}];
  }

  function test_randomEdits(data) {
    const inserts = ["", " ", "x", "'", '"', "`", "${", "}", ":", "/*", "*/", "//", "\n", "\r\n", "20", "?", "漢", "😀"];
    let seed = 0x91cafe;
    function random(bound) {
      seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
      return seed % bound;
    }
    let text = data.text;
    let cached = Highlight.analyze(text, data.tag);
    for (let edit = 0; edit < 240; ++edit) {
      const offset = random(text.length + 1);
      text = text.slice(0, offset) + inserts[random(inserts.length)] + text.slice(offset + random(4));
      cached = Highlight.analyze(text, data.tag, cached);
      const fresh = Highlight.analyze(text, data.tag);
      compare(cached.rows, fresh.rows, "edit " + edit);
      compare([...Highlight.declaredIds(cached)], [...Highlight.declaredIds(fresh)]);
      for (let row = 0; row < fresh.rows.length; ++row)
        compare(painted(cached, row), painted(fresh, row));
    }
  }

  function test_palette_data() {
    return [
      {tag: "MacOS dark", roles: ["#1e1e1e", "#f5f5f7", "#0a84ff", "#30d158", "#bf5af2", "#ff453a", "#f88349", "#98989d"]},
      {tag: "MacOS light", roles: ["#f2f2f7", "#1d1d1f", "#007aff", "#34c759", "#af52de", "#ff3b30", "#f88349", "#8a8a8f"]},
      {tag: "Catppuccin dark", roles: ["#1e1e2e", "#cdd6f4", "#cba6f7", "#94e2d5", "#fab387", "#f38ba8", "#f29f1a", "#a3b4eb"]},
      {tag: "Catppuccin light", roles: ["#eff1f5", "#4c4f69", "#8839ef", "#40a02b", "#fe640b", "#d20f39", "#f29f1a", "#6c6f85"]}
    ];
  }

  function test_palette(data) {
    const roleNames = ["mSurface", "mOnSurface", "mPrimary", "mTertiary", "mSecondary", "mError", "mStandout", "mOnSurfaceVariant"];
    const theme = {};
    roleNames.forEach((name, index) => theme[name] = Qt.color(data.roles[index]));
    const colours = Highlight.palette(theme);
    compare(colours.plain, theme.mOnSurface);
    compare(colours.id, colours.property);
    compare(colours.jsonKey, colours.property);
    compare(colours.regex, colours.string);
    compare(colours.template, colours.number);
    compare(colours.type, colours.operator);
    compare(colours.escape, colours.operator);
    compare(colours.templateDelimiter, colours.operator);
    function linear(channel) {
      return channel <= 0.04045 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4);
    }
    function luminance(color) {
      return 0.05 + linear(color.r) * 0.2126 + linear(color.g) * 0.7152 + linear(color.b) * 0.0722;
    }
    const bg = luminance(theme.mSurface);
    for (const [kind, ink] of Object.entries(colours)) {
      const fg = luminance(ink);
      verify(Math.max(fg, bg) / Math.min(fg, bg) >= 4.5, kind + ": " + ink);
    }
    if (data.tag === "MacOS light")
      compare(String(colours.type), "#2a7d40");
  }

  function test_paletteFallback() {
    const surface = Qt.color("#666666");
    const plain = Qt.color("#777777");
    compare(Highlight.contrastingInk(surface, plain, surface), plain);
  }
}
