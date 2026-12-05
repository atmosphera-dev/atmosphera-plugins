pragma ComponentBehavior: Bound
import QtQuick
import org.kde.syntaxhighlighting
import "SyntaxHighlighting.js" as SyntaxHighlighting

SyntaxHighlighter {
  id: root

  required property TextEdit editor
  required property string fileName
  required property color background

  textEdit: root.editor
  definition: Repository.definitionForFileName(root.fileName)
  theme: Repository.defaultTheme(SyntaxHighlighting.isDarkBackground(root.background)
    ? Repository.DarkTheme : Repository.LightTheme)
}
