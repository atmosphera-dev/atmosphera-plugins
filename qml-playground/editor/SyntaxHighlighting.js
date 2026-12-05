.pragma library

var component = null;

function attachHighlighter(editor, fileName, background) {
  // Cache compilation (including a missing import), not the editor attachment.
  if (component === null)
    component = Qt.createComponent(Qt.resolvedUrl("OptionalSyntaxHighlighting.qml"));
  if (component.errorString())
    return null;
  return component.createObject(editor, {editor, fileName, background});
}

function isDarkBackground(color) {
  // Perceived brightness of the actual editor surface in sRGB.
  return 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b < 0.5;
}
