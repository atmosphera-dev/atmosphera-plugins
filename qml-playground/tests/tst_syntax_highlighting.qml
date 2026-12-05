pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../editor/SyntaxHighlighting.js" as SyntaxHighlighting

TestCase {
  id: test
  name: "PlaygroundSyntaxHighlighting"
  property string fileName: "widgets/Clock.qml"
  property color background: "#161820"

  Component {
    id: editComponent
    TextEdit {
      textFormat: TextEdit.PlainText
      text: "import QtQuick\nItem {}"
    }
  }

  function test_isDarkBackground() {
    verify(SyntaxHighlighting.isDarkBackground(Qt.color("#161820")));
    verify(!SyntaxHighlighting.isDarkBackground(Qt.color("#faf8f6")));
    verify(!SyntaxHighlighting.isDarkBackground(Qt.color("lime")));
    verify(SyntaxHighlighting.isDarkBackground(Qt.color("blue")));
  }

  function test_attachment() {
    const edit = createTemporaryObject(editComponent, test);
    verify(edit);
    const highlighter = SyntaxHighlighting.attachHighlighter(edit,
      Qt.binding(() => test.fileName), Qt.binding(() => test.background));
    if (highlighter === null) {
      compare(edit.text, "import QtQuick\nItem {}");
      verify(!edit.readOnly);
      compare(SyntaxHighlighting.attachHighlighter(edit, "Clock.qml", background), null);
      console.info("SYNTAX_UNIT Plain");
      return;
    }

    compare(highlighter.textEdit, edit);
    compare(highlighter.definition.name, "QML");
    const darkName = highlighter.theme.name;
    verify(darkName.length > 0);
    fileName = "widgets/Clock.js";
    tryCompare(highlighter, "fileName", "widgets/Clock.js");
    compare(highlighter.definition.name, "JavaScript");
    background = "#faf8f6";
    tryVerify(() => highlighter.theme.name.length > 0 && highlighter.theme.name !== darkName);
    compare(edit.text, "import QtQuick\nItem {}");
    console.info("SYNTAX_UNIT Attached with reactive definition and theme");
  }
}
