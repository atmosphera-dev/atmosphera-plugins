.pragma library

const nonExtensible = ["Component", "ListElement"];
const identifier = /^[A-Za-z_$\u0080-\uffff][\w$\u0080-\uffff]*$/;
const numericLiteral = /^(?:0[xX][\da-fA-F]+|0[bB][01]+|0[oO][0-7]+|(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?)$/;
const keywords = new Set(("as break case catch class component const continue debugger default delete do else enum export extends finally for from function if import in instanceof let new on pragma property readonly required return signal super switch this throw try typeof var void while with yield").split(" "));
const delimiters = {"{": "}", "[": "]", "(": ")"};

// Mirror preview_admission.py's lexical boundaries; this scanner only locates
// declarations, not what a preview is allowed to run. Keep UTF-16 offsets
// for Qt's columns and leave the original bytes/line breaks alone.
function sourceTokens(text) {
  const token = /\/\/[^\r\n]*|\/\*[\s\S]*?\*\/|"(?:\\[\s\S]|[^"\\])*"|'(?:\\[\s\S]|[^'\\])*'|\s+|===|!==|==|!=|=>|>>>?=|<<=|\*\*=|&&=|\|\|=|\?\?=|[+*/%&|^\-]=|\+\+|--|\?\.|\?\?|&&|\|\||[A-Za-z_$\u0080-\uffff][\w$\u0080-\uffff]*|0[xX][\da-fA-F]+|0[bB][01]+|0[oO][0-7]+|(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?|[^]/g;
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
          tokens.push(Object.assign(location, {value, end: offset}));
    }
    return !interpolation;
  }

  return scan(false) ? tokens : [];
}

function objectDeclarations(text, tokens = sourceTokens(text)) {
  // Never redeclare a name already used by the source.
  if (tokens.some(token => token.value === "__pgLoc"))
    return [];
  const declarations = [];
  const stack = [];
  const word = /^[A-Za-z_$][\w$]*$/;
  const typeName = /^[A-Z][\w]*$/;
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
    const close = delimiters[token.value];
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
  const tokens = sourceTokens(text);
  if (tokens.some(token => token.value === "__pgId"))
    return {text, lines: Object.create(null)};
  const declarations = objectDeclarations(text, tokens);
  const ids = sourceIds(tokens, declarations);
  let argument = "name";
  while (ids.includes(argument))
    argument += "_";
  const cases = ids.map(name => `case ${JSON.stringify(name)}: return ${name};`).join(" ");
  const lines = Object.create(null);
  let source = "";
  let offset = 0;
  for (const object of declarations) {
    if (!object.markable)
      continue;
    const location = JSON.stringify(`${file}:${object.line}`);
    const marker = ` property string __pgLoc: ${location}; function __pgId(${argument}) { switch (${argument}) { ${cases} } } `;
    const spans = lines[object.braceLine] ?? (lines[object.braceLine] = []);
    spans.push({column: object.column, length: marker.length});
    source += text.slice(offset, object.offset) + marker;
    offset = object.offset;
  }
  return {text: source + text.slice(offset), lines};
}

function sourceIds(tokens, declarations) {
  const ids = new Set();
  const {parent} = tokenStructure(tokens);
  const blocks = new Set(declarations.map(row => row.offset));
  for (let i = 0; i + 2 < tokens.length; ++i) {
    const name = tokens[i + 2].value;
    if (tokens[i].value === "id" && tokens[i + 1].value === ":" && identifier.test(name) && !keywords.has(name) && blocks.has(tokens[parent[i]]?.end))
      ids.add(name);
  }
  return Array.from(ids);
}

function tokenStructure(tokens) {
  const close = new Map();
  const parent = [];
  const stack = [];
  for (let i = 0; i < tokens.length; ++i) {
    const value = tokens[i].value;
    const open = stack[stack.length - 1];
    if (open !== undefined && delimiters[tokens[open].value] === value) {
      close.set(open, i);
      stack.pop();
    }
    parent.push(stack[stack.length - 1]);
    if (Object.prototype.hasOwnProperty.call(delimiters, value))
      stack.push(i);
  }
  return {close, parent};
}

function memberStart(tokens, end) {
  let first = end;
  while (first > 1 && [".", "?."].includes(tokens[first - 1].value)) {
    if (!identifier.test(tokens[first - 2].value) || keywords.has(tokens[first - 2].value))
      return -1;
    first -= 2;
  }
  return first;
}

function qmlBindingAt(tokens, structure, block, index) {
  const {close} = structure;
  let binding = null;
  let declaration = false;
  for (let i = block + 1; i < (close.get(block) ?? tokens.length); ++i) {
    const current = tokens[i];
    const previous = tokens[i - 1];
    const continuation = [".", "?.", "?", "||", "??", "&&", "+", "-", "*", "/"];
    if (current.value === ";" || (current.line > previous.line && !continuation.includes(current.value) && !continuation.includes(previous.value) && ![":", "="].includes(previous.value))) {
      if (i > index) {
        if (binding)
          binding.rhsEnd = i;
        break;
      }
      binding = null;
      declaration = false;
    }
    if (current.value === "property" && !binding)
      declaration = true;
    if (!binding && current.value === ":" && identifier.test(previous.value) && !keywords.has(previous.value)) {
      const first = memberStart(tokens, i - 1);
      if (first >= 0) {
        const name = tokens.slice(first, i).map(token => token.value).join("");
        binding = {name, type: declaration ? tokens[first - 1]?.value ?? "" : "", start: first,
          colon: i, rhsEnd: close.get(block) ?? tokens.length, handler: /^on[A-Z]/.test(name)};
      }
    }
    if (close.has(i))
      i = close.get(i);
  }
  return binding;
}

function literalIsResult(tokens, close, first, end, target, targetEnd) {
  while (tokens[first]?.value === "(" && close.get(first) === end - 1) {
    ++first;
    --end;
  }
  if (first === target && end === targetEnd)
    return true;
  let condition = -1;
  let nesting = 0;
  let fallback = -1;
  for (let i = first; i < end; ++i) {
    if (close.has(i)) {
      i = close.get(i);
      continue;
    }
    switch (tokens[i].value) {
    case "?":
      if (condition < 0)
        condition = i;
      ++nesting;
      break;
    case ":":
      if (condition >= 0 && --nesting === 0)
        return target > condition && (target < i ? literalIsResult(tokens, close, condition + 1, i, target, targetEnd)
            : literalIsResult(tokens, close, i + 1, end, target, targetEnd));
      break;
    case "||":
    case "??":
      if (condition < 0)
        fallback = i;
      break;
    case ",":
    case "=":
      return false;
    }
  }
  return fallback >= 0 && (target < fallback ? literalIsResult(tokens, close, first, fallback, target, targetEnd)
      : literalIsResult(tokens, close, fallback + 1, end, target, targetEnd));
}

function partAt(text, line, column) {
  const tokens = sourceTokens(text);
  const index = tokens.findIndex(token => token.line === line && token.column <= column && column < token.column + token.end - token.offset);
  if (index < 0)
    return null;
  const token = tokens[index];
  const value = token.value;
  const structure = tokenStructure(tokens);
  const declarations = new Set(objectDeclarations(text, tokens).map(row => row.offset));
  let objectBlock = structure.parent[index];
  while (objectBlock !== undefined && !declarations.has(tokens[objectBlock].end))
    objectBlock = structure.parent[objectBlock];
  if (objectBlock === undefined)
    return null;
  let block = objectBlock;
  if (tokens[structure.parent[index]]?.value === "{" && structure.parent[index] !== block && structure.parent[structure.parent[index]] === block) {
    const inner = structure.parent[index];
    if (tokens[inner - 1]?.value !== "=>" && !keywords.has(tokens[inner - 1]?.value) && identifier.test(tokens[inner - 1]?.value ?? ""))
      block = inner;
  }
  const binding = qmlBindingAt(tokens, structure, block, index);
  const pack = (kind, first, end, chain = [], relatedBinding = null) => ({kind, start: tokens[first].offset,
    end: tokens[end - 1].end, chain, binding: relatedBinding});
  const before = tokens[index - 1]?.value;
  const after = tokens[index + 1]?.value;
  const onBindingName = binding && index >= binding.start && index < binding.colon;
  if (binding?.name === "id")
    return index === binding.colon + 1 && identifier.test(value) ? pack("id", index, index + 1, [value], binding) : null;
  if (value === "true" || value === "false" || numericLiteral.test(value) || /^["']/.test(value) ||
      (["-", "+"].includes(value) && numericLiteral.test(after ?? ""))) {
    const negativeOrPositive = ["-", "+"].includes(value);
    const sign = negativeOrPositive ? index : ["-", "+"].includes(before) && numericLiteral.test(value) ? index - 1 : -1;
    const unary = sign >= 0 && [":", "(", "[", ",", "?", "=", "return", "||", "??", "+", "-", "*", "/"].includes(tokens[sign - 1]?.value);
    if (negativeOrPositive && !unary)
      return null;
    const first = unary ? sign : index;
    const end = index + (negativeOrPositive ? 2 : 1);
    const related = binding && !binding.handler && literalIsResult(tokens, structure.close, binding.colon + 1, binding.rhsEnd, first, end);
    return pack("literal", first, end, [], related ? binding : null);
  }
  if (!identifier.test(value) || keywords.has(value))
    return null;
  const first = memberStart(tokens, index);
  if (first < 0 || ["component", "function", "new", "signal", "property"].includes(tokens[first - 1]?.value))
    return null;
  let tail = index + 1;
  while ([".", "?."].includes(tokens[tail]?.value) && identifier.test(tokens[tail + 1]?.value ?? ""))
    tail += 2;
  if (tokens[tail]?.value === "{" || (after === ":" && !onBindingName && tokens[structure.parent[index]]?.value === "{" && ["{", ","].includes(before)))
    return null;
  const chain = tokens.slice(first, index + 1).filter((_, i) => i % 2 === 0).map(row => row.value);
  if (onBindingName)
    return binding.handler ? null : pack("binding", first, index + 1, chain, binding);
  if (binding?.type && index < binding.start)
    return null;
  if (after === "(" || (after === "?." && tokens[index + 2]?.value === "(")) {
    const close = structure.close.get(index + (after === "(" ? 1 : 2));
    if (!binding || binding.handler || close === undefined || first !== binding.colon + 1 || close + 1 !== binding.rhsEnd)
      return null;
    return pack("call", first, close + 1, chain, binding);
  }
  return pack("chain", first, index + 1, chain);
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
