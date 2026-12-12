pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../editor/SyntaxHighlighting.js" as SyntaxHighlighting

TestCase {
  name: "PlaygroundSyntaxHighlighting"

  function test_isDarkBackground() {
    verify(SyntaxHighlighting.isDarkBackground(Qt.color("#161820")));
    verify(!SyntaxHighlighting.isDarkBackground(Qt.color("#faf8f6")));
    verify(!SyntaxHighlighting.isDarkBackground(Qt.color("lime")));
    verify(SyntaxHighlighting.isDarkBackground(Qt.color("blue")));
  }
}
