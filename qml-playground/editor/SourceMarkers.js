.pragma library

const nonExtensible = ["Component", "ListElement"];

// Mirror preview_admission.py's lexical boundaries; this scanner only locates
// declarations, not what a preview is allowed to run. Keep UTF-16 offsets
// for Qt's columns and leave the original bytes/line breaks alone.
function sourceTokens(text) {
  const token = /\/\/[^\r\n]*|\/\*[\s\S]*?\*\/|"(?:\\[\s\S]|[^"\\])*"|'(?:\\[\s\S]|[^'\\])*'|\s+|===|!==|==|!=|=>|>>>?=|<<=|\*\*=|&&=|\|\|=|\?\?=|[+*/%&|^\-]=|\+\+|--|\?\.|\?\?|&&|\|\||[A-Za-z_$\u0080-\uffff][\w$\u0080-\uffff]*|[^]/g;
  const regexp = /^\/(?:\\[^\r\n]|\[(?:\\[^\r\n]|[^\]\\\r\n])*\]|[^/\[\\\r\n])+\/[A-Za-z]*/;
  const regexpAfter = ["(", "[", "{", "=", ":", ",", "return", "?", "=>", "!", ";", "&&", "||"];
  const tokens = [];
  let offset = 0;
  let line = 1;
  let lineStart = 0;

  function advance(end) {
    const breaks = /\r\n|\r|\n/g;
    const piece = text.slice(offset, end);
    for (let match; (match = breaks.exec(piece));) {
      ++line;
      lineStart = offset + breaks.lastIndex;
    }
    offset = end;
  }

  function template() {
    advance(offset + 1);
    while (offset < text.length) {
      if (text[offset] === "\\") {
        advance(offset + (text.startsWith("\r\n", offset + 1) ? 3 : 2));
      } else if (text[offset] === "`") {
        advance(offset + 1);
        return true;
      } else if (text.startsWith("${", offset)) {
        advance(offset + 2);
        if (!scan(true))
          return false;
      } else {
        advance(offset + (text.startsWith("\r\n", offset) ? 2 : 1));
      }
    }
    return false;
  }

  function scan(interpolation) {
    let depth = 0;
    let previous = "";
    while (offset < text.length) {
      token.lastIndex = offset;
      const raw = token.exec(text)[0];
      const location = {offset, line, column: offset - lineStart + 1};
      let value = raw;
      if (raw === "`") {
        if (!template())
          return false;
        value = "<literal>";
      } else {
        if (raw === '"' || raw === "'" || raw === "\\" || (raw === "/" && text[offset + 1] === "*"))
          return false;
        if (raw === "/" && (!previous || regexpAfter.includes(previous))) {
          const match = regexp.exec(text.slice(offset));
          if (match) {
            advance(offset + match[0].length);
            value = "<literal>";
          }
        }
        if (offset === location.offset)
          advance(offset + raw.length);
        if (/^\s|^\/\//.test(raw) || raw.startsWith("/*"))
          continue;
      }
      if (interpolation && value === "}" && depth === 0)
        return true;
      depth += Number(value === "{") - Number(value === "}");
      previous = value;
      if (!interpolation)
        tokens.push(Object.assign(location, {value}));
    }
    return !interpolation;
  }

  return scan(false) ? tokens : [];
}

function objectDeclarations(text) {
  const tokens = sourceTokens(text);
  // Never redeclare a name already used by the source.
  if (tokens.some(token => token.value === "__pgLoc"))
    return [];
  const declarations = [];
  const stack = [];
  const word = /^[A-Za-z_$][\w$]*$/;
  const typeName = /^[A-Z][\w]*$/;
  const closers = {"{": "}", "[": "]", "(": ")"};
  const endLine = text.split(/\r\n|\r|\n/).length;

  function qualifiedStart(index) {
    while (tokens[index - 1]?.value === ".") {
      if (!word.test(tokens[index - 2]?.value ?? ""))
        return -1;
      index -= 2;
    }
    return index;
  }

  for (let i = 0; i < tokens.length; ++i) {
    const token = tokens[i];
    const top = stack[stack.length - 1];
    const previous = tokens[i - 1]?.value;
    let qml = top?.qml ?? true;
    let declaration = null;
    if (token.value === "{") {
      let name = i - 1;
      // The QML property-value-source form is `Type on property { ... }`.
      if (qml && word.test(previous ?? "")) {
        const start = qualifiedStart(name);
        if (start < 0)
          return [];
        if (tokens[start - 1]?.value === "on")
          name = start - 2;
      }
      const type = tokens[name]?.value ?? "";
      const enumBody = tokens[name - 1]?.value === "enum";
      if (qml && !enumBody && typeName.test(type)) {
        let start = qualifiedStart(name);
        if (start < 0)
          return [];
        if (tokens[start - 3]?.value === "component")
          start -= 3;
        declaration = {type, line: tokens[start].line, endLine,
          braceLine: token.line, offset: token.offset + 1, column: token.column + 1,
          markable: !nonExtensible.includes(type)};
        declarations.push(declaration);
      }
      // A lower-case group (anchors/font/etc.) can contain QML values. Other
      // braces begin a JS block/expression, whose contents are not QML.
      qml = qml && !enumBody && (!!declaration || word.test(previous ?? ""));
    } else if (token.value === "(") {
      qml = false;
    }
    const close = closers[token.value];
    if (close) {
      stack.push({close, qml, declaration});
    } else if (token.value === top?.close) {
      if (top.declaration)
        top.declaration.endLine = token.line;
      stack.pop();
    }
  }
  return declarations;
}

function markSource(text, file) {
  const lines = Object.create(null);
  let source = "";
  let offset = 0;
  for (const object of objectDeclarations(text)) {
    if (!object.markable)
      continue;
    const location = JSON.stringify(`${file}:${object.line}`);
    const marker = ` property string __pgLoc: ${location};`;
    const spans = lines[object.braceLine] ?? (lines[object.braceLine] = []);
    spans.push({column: object.column, length: marker.length});
    source += text.slice(offset, object.offset) + marker;
    offset = object.offset;
  }
  return {text: source + text.slice(offset), lines};
}

function declarationAt(text, line, declarations = objectDeclarations(text)) {
  // The latest open declaration is the innermost one on this source line.
  let match = null;
  for (const declaration of declarations)
    if (line >= declaration.line && line <= declaration.endLine)
      match = declaration;
  return match?.markable ? match : null;
}

function unmarkColumn(line, column) {
  for (const span of line ?? []) {
    if (column < span.column)
      break;
    column = Math.max(span.column, column - span.length);
  }
  return column;
}
