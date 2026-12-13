pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../editor" as Editor

Item {
  id: fixture
  width: 420
  height: 240

  Component {
    id: sourceFixture
    TextEdit {
      width: fixture.width
      textFormat: TextEdit.PlainText
      wrapMode: TextEdit.NoWrap
    }
  }

  Component {
    id: coloursFixture
    Editor.CodeColours {
      width: fixture.width
      theme: EditorTestTheme
      mode: "qml"
      viewportTop: 0
      viewportHeight: fixture.height
    }
  }

  TestCase {
    name: "PlaygroundCodeColours"
    when: windowShown

    function test_markupAndSettledIds() {
      const line = "  text: \"<&>\t😀\" + element.name";
      const source = createTemporaryObject(sourceFixture, fixture, {text: "Item {\n" + line + "\n  id: element\n}"});
      const colours = createTemporaryObject(coloursFixture, fixture, {source});
      verify(colours);
      tryVerify(() => colours.ids?.has("element"));
      const row = colours.children.find(item => item.rowIndex === 1);
      verify(row);
      compare(row.getText(0, row.length), line);
      verify(row.readOnly && !row.activeFocus);
      compare(row.tabStopDistance, source.tabStopDistance);
      const offset = colours.analysis.offsets[1];
      const html = colours.markup(1, "<仮>", offset + line.indexOf("text") + 1);
      verify(html.includes("text-decoration: underline\">&lt;仮&gt;</span>"));
      verify(!colours.markup(0, "<仮>", offset).includes("text-decoration"));
      verify(colours.markup(1, "語", offset + line.length).includes("text-decoration: underline\">語</span>"));
      verify(row.text.includes(`color:${colours.inks.id};">element</span>`));

      source.text = source.text.replace("id: element", "id: renamed");
      tryVerify(() => colours.ids?.has("renamed"));
      verify(!colours.ids.has("element"));
      verify(RegExp(`color:${colours.inks.plain};">\\s*element</span>`).test(row.text));
      colours.mode = "";
      compare(colours.analysis.rows.length, 0);
      compare(colours.children.filter(item => item.rowIndex !== undefined).length, 0);
    }

    function test_visibleRowsAndOverscan() {
      const source = createTemporaryObject(sourceFixture, fixture, {text: "// line\n".repeat(80)});
      const colours = createTemporaryObject(coloursFixture, fixture, {source});
      const line = colours.rowBox(20);
      verify(line.y > 0);
      colours.viewportTop = line.y + 1;
      colours.viewportHeight = colours.rowBox(25).y - colours.viewportTop;
      compare(colours.firstRow, 19);
      compare(colours.afterLastRow, 26);
      const rendered = colours.children.filter(item => item.rowIndex !== undefined);
      compare(rendered.map(item => item.rowIndex), [19, 20, 21, 22, 23, 24, 25]);
      for (const row of rendered)
        compare(row.y, colours.rowBox(row.rowIndex).y);
    }
  }
}
