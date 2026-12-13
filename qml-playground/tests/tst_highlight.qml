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
    compare(kindAt(data, 4, "stuff"), "property");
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

  function test_declaredProperties() {
    const data = Highlight.analyze("Item {\n  required property int fontSize\n  readonly property Item child: root\n  default property list<Item> children\n  property string\n    title\n  function sample() { const fontSize = 4; return fontSize }\n  id: root\n}", "qml");
    compare(kindAt(data, 1, "fontSize"), "property");
    compare(kindAt(data, 2, "Item"), "type");
    compare(kindAt(data, 2, "child"), "property");
    compare(kindAt(data, 3, "children"), "property");
    compare(kindAt(data, 5, "title"), "property");
    compare(kindAt(data, 6, "fontSize"), "plain");
    compare(kindAt(data, 6, "fontSize", 1), "plain");
  }

  function test_clockBindings_data() {
    // The complete member lines from the Clock Panel.qml review fixture.
    return [
      {tag: "id", line: "  id: root", names: ["id"], value: "root", valueKind: "id"},
      {tag: "precision", line: "    precision: SystemClock.Minutes", names: ["precision"], value: "SystemClock", valueKind: "plain"},
      {tag: "anchors.fill", line: "    anchors.fill: parent", names: ["anchors", "fill"], value: "parent", valueKind: "plain"},
      {tag: "color", line: "    color: root.theme.mSurface", names: ["color"], value: "mSurface", valueKind: "plain"},
      {tag: "radius", line: "    radius: root.theme.radiusL", names: ["radius"], value: "radiusL", valueKind: "plain"},
      {tag: "border.width", line: "    border.width: root.theme.borderS", names: ["border", "width"], value: "borderS", valueKind: "plain"},
      {tag: "Layout.fillWidth", line: "      Layout.fillWidth: true", names: ["Layout", "fillWidth"], value: "true", valueKind: "keyword"},
      {tag: "font.pointSize", line: "        font.pointSize: root.theme.fontSizeL", names: ["font", "pointSize"], value: "fontSizeL", valueKind: "plain"},
      {tag: "Accessible.name", line: '        Accessible.name: root.pluginApi.tr("calendar") + ": " + text', names: ["Accessible", "name"], value: '"calendar"', valueKind: "string"}
    ];
  }

  function test_clockBindings(data) {
    const analysis = Highlight.analyze("Item {\n" + data.line + "\n}", "qml");
    for (const name of data.names)
      compare(kindAt(analysis, 1, name), "property", name);
    compare(kindAt(analysis, 1, ":"), "operator");
    if (data.names.length > 1)
      compare(kindAt(analysis, 1, "."), "operator");
    compare(kindAt(analysis, 1, data.value), data.valueKind);
  }

  function test_multilineBindingPath() {
    const source = "Item {\n  anchors. /* group */\n    fill\n    : parent\n  width: root.\n    width\n}";
    const analysis = Highlight.analyze(source, "qml");
    compare(kindAt(analysis, 1, "anchors"), "property");
    compare(kindAt(analysis, 1, "/* group */"), "comment");
    compare(kindAt(analysis, 2, "fill"), "property");
    compare(kindAt(analysis, 5, "width"), "plain");

    const edited = Highlight.analyze(source.replace(": parent", "+ parent"), "qml", analysis);
    verify(edited.rows[1] === analysis.rows[1]);
    compare(kindAt(edited, 1, "anchors"), "plain");
    compare(kindAt(edited, 2, "fill"), "plain");
    compare(edited.rows, Highlight.analyze(edited.text, "qml").rows);
  }

  function test_colonContextsInQml() {
    const data = Highlight.analyze([
      "Item {",
      "  width: choose ? root.width : 10",
      "  height: choose ? first && second",
      "    ? root.width : 20",
      "    : 30",
      "  opacity: choose ? first",
      "    + second",
      "    : 1",
      "  onTriggered: {",
      "    switch (x) { case x: break; }",
      "    label: for (;;) break label;",
      "    const options = { key: true, value: choose ? x : y };",
      "  }",
      "  visible: true",
      "}"
    ].join("\n"), "qml");
    compare(kindAt(data, 1, "width"), "property");
    compare(kindAt(data, 1, "width", 1), "plain");
    compare(kindAt(data, 3, "width"), "plain");
    compare(kindAt(data, 6, "second"), "plain");
    compare(kindAt(data, 9, "x", 1), "plain");
    compare(kindAt(data, 10, "label"), "plain");
    compare(kindAt(data, 11, "key"), "property");
    compare(kindAt(data, 11, "value"), "property");
    compare(kindAt(data, 11, "x"), "plain");
    compare(kindAt(data, 13, "visible"), "property");
  }

  function test_javascript() {
    const data = Highlight.analyze("switch (x) { case x: break; default: break; }\nlabel: for (;;) break label;\nconst value = choose ? x : { key: true,\n  next /* comment */\n  : 0x1f, 'quoted': false };\nif (value) /[a/]+\\//gi.test(value);\nconst ratio = 12 / 3 / 2;\nlet other = null ?? undefined;", "js");
    compare(kindAt(data, 0, "x", 1), "plain");
    compare(kindAt(data, 0, "case"), "keyword");
    for (const bracket of "{}()")
      compare(kindAt(data, 0, bracket), "plain");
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
    compare(kindAt(data, 3, "}", 1), "plain");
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
    // Input roles and expected ink groups from the three-variant spec.
    return [
      {tag: "MacOS dark", roles: "1e1e1e f5f5f7 0a84ff 30d158 bf5af2 ff453a f88349 98989d", rich: "0a84ff 30d158 bf5af2 ff453a f88349", balanced: "0a84ff 30d158 f88349", simple: "0a84ff f88349", comment: "98989d"},
      {tag: "MacOS light", roles: "f2f2f7 1d1d1f 007aff 34c759 af52de ff3b30 f88349 8a8a8f", rich: "006adf 007c2d a042ce dc0007 b54a00", balanced: "006adf 007c2d b54a00", simple: "006adf b54a00", comment: "6c6c71"},
      {tag: "Catppuccin dark", roles: "1e1e2e cdd6f4 cba6f7 94e2d5 fab387 f38ba8 f29f1a a3b4eb", rich: "cba6f7 94e2d5 fab387 f38ba8 f29f1a", balanced: "cba6f7 94e2d5 f29f1a", simple: "cba6f7 f29f1a", comment: "a3b4eb"},
      {tag: "Catppuccin light", roles: "eff1f5 4c4f69 8839ef 40a02b fe640b d20f39 f29f1a 6c6f85", rich: "8839ef 207e00 bb4600 d20f39 986100", balanced: "8839ef 207e00 986100", simple: "8839ef 986100", comment: "696c82"},
      {tag: "Nord dark", roles: "2e3440 eceff4 8fbcbb 5e81ac 88c0d0 bf616a d18663 d8dee9", rich: "8fbcbb 7ba0cc 88c0d0 e4828a d68b68", balanced: "8fbcbb 7ba0cc d68b68", simple: "8fbcbb d68b68", comment: "d8dee9"},
      {tag: "Nord light", roles: "eceff4 2e3440 5e81ac 6fa9a8 64adc2 bf616a d18663 4c566a", rich: "4b6d97 3b7474 267286 aa4f58 a05a38", balanced: "4b6d97 3b7474 a05a38", simple: "4b6d97 a05a38", comment: "4c566a"},
      {tag: "Gruvbox dark", roles: "282828 fbf1c7 b8bb26 83a598 fabd2f fb4934 fd87c0 ebdbb2", rich: "b8bb26 83a598 fabd2f ff543f fd87c0", balanced: "b8bb26 83a598 fd87c0", simple: "b8bb26 fd87c0", comment: "ebdbb2"},
      {tag: "Gruvbox light", roles: "fbf1c7 3c3836 98971a 458588 d79921 cc241d fd87c0 7c6f64", rich: "717000 357679 906300 cc241d b4457e", balanced: "717000 357679 b4457e", simple: "717000 b4457e", comment: "786b60"},
      {tag: "Noctalia dark", roles: "070722 f3edf7 fff59b 9bfece a9aefe fd4663 f594cf 7c80b4", rich: "fff59b 9bfece a9aefe fd4663 f594cf", balanced: "fff59b 9bfece f594cf", simple: "fff59b f594cf", comment: "7c80b4"},
      {tag: "Noctalia light", roles: "e6e8fa 0e0e43 5d65f5 0e0e43 8e93d8 fd4663 f594cf 4b55c8", rich: "5156e5 5f62a3 5f62a3 cd003f a14881", balanced: "5156e5 5f62a3 a14881", simple: "5156e5 a14881", comment: "4b55c8"},
      {tag: "Wallpaper dark", roles: "131313 e2e2e2 7dd0ff cbc1e9 b6c9d7 ffb4ab fa9134 c6c6c6", rich: "7dd0ff cbc1e9 b6c9d7 ffb4ab fa9134", balanced: "7dd0ff cbc1e9 fa9134", simple: "7dd0ff fa9134", comment: "c6c6c6"},
      {tag: "Wallpaper light", roles: "f9f9f9 1b1b1b 00658b 615a7c 4e616d ba1a1a fa9134 474747", rich: "00658b 615a7c 4e616d ba1a1a ab5b00", balanced: "00658b 615a7c ab5b00", simple: "00658b ab5b00", comment: "474747"}
    ];
  }

  function test_palette(data) {
    const roleNames = ["mSurface", "mOnSurface", "mPrimary", "mTertiary", "mSecondary", "mError", "mStandout", "mOnSurfaceVariant"];
    const theme = {};
    data.roles.split(" ").forEach((value, index) => theme[roleNames[index]] = Qt.color("#" + value));
    const expected = {
      rich: [["keyword"], ["type", "operator", "escape", "templateDelimiter"], ["property", "id", "jsonKey"], ["string", "regex"], ["number", "template"]],
      balanced: [["type", "id"], ["property", "jsonKey"], ["string", "template", "number", "regex", "escape"]],
      simple: [["type"], ["string", "template", "number", "regex", "escape"]]
    };
    compare(Highlight.palette(theme), Highlight.palette(theme, "rich"));
    for (const [scheme, groups] of Object.entries(expected)) {
      const colours = Highlight.palette(theme, scheme);
      const accents = data[scheme].split(" ");
      compare(Object.keys(colours).length, 14);
      compare(String(colours.comment), "#" + data.comment);
      for (const [kind, ink] of Object.entries(colours)) {
        verify(Highlight.contrast(ink, theme.mSurface) >= 4.5, `${scheme}/${kind}: ${ink}`);
        if (kind !== "comment") {
          const group = groups.findIndex(kinds => kinds.includes(kind));
          compare(String(ink), group < 0 ? String(theme.mOnSurface) : "#" + accents[group], `${scheme}/${kind}`);
        }
      }
    }
  }

  function test_paletteStyles() {
    compare(Highlight.schemeName("constructor"), "rich");
    compare(Highlight.schemeStyle("rich").bold, ["keyword"]);
    compare(Highlight.schemeStyle("balanced").bold, ["keyword", "templateDelimiter", "type", "escape"]);
    compare(Highlight.schemeStyle("simple").bold, ["keyword", "escape"]);
    for (const scheme of ["rich", "balanced", "simple"])
      compare(Highlight.schemeStyle(scheme).slanted, ["comment"]);
  }

  function test_paletteFallback() {
    const surface = Qt.color("#666666");
    const plain = Qt.color("#777777");
    compare(Highlight.readableInk(surface, plain, surface), plain);
  }
}
