.pragma library

const nonExtensible = ["Component", "ListElement"];
const identifier = /^[A-Za-z_$\u0080-\uffff][\w$\u0080-\uffff]*$/;
const numericLiteral = /^(?:0[xX][\da-fA-F]+|0[bB][01]+|0[oO][0-7]+|(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?)$/;
const keywords = new Set(("as break case catch class component const continue debugger default delete do else enum export extends finally for from function if import in instanceof let new on pragma property readonly required return signal super switch this throw try typeof var void while with yield").split(" "));
const delimiters = {"{": "}", "[": "]", "(": ")"};
const markerNames = new Set(["__pgLoc", "__pgDeclaration", "__pgId", "__pgCalls", "__pgCall", "__pgOptional", "__pgReceiver"]);
const controlHeaders = new Set(["if", "for", "while", "switch", "with", "catch"]);

function noteTextRevision(previous, text) {
  return previous?.text === text ? previous : {text, number: (previous?.number ?? -1) + 1};
}

function sourceLines(text) {
  const all = [0];
  const lf = [0];
  const breaks = /\r\n|\r|\n/g;
  for (let match; (match = breaks.exec(text));) {
    all.push(breaks.lastIndex);
    // Diagnostic navigation has always counted LF, not standalone CR.
    if (match[0] !== "\r")
      lf.push(breaks.lastIndex);
  }
  return {all, lf};
}

function positionInSource(text, starts, offset) {
  let low = 0;
  let high = starts.length;
  while (low + 1 < high) {
    const mid = (low + high) >> 1;
    if (starts[mid] <= offset)
      low = mid;
    else
      high = mid;
  }
  // Match splitting the prefix: between CR and LF it ends in a lone CR.
  if (starts[high] === offset + 1 && text[offset - 1] === "\r" && text[offset] === "\n")
    return {line: high + 1, column: 1};
  return {line: low + 1, column: offset - starts[low] + 1};
}

// The editor owns this cache. A new revision drops the entire old analysis;
// diagnostics need line starts, but only inspection needs lexical analysis.
function analysisFor(cache, revision) {
  if (cache.revision === revision)
    return cache.analysis;
  const text = revision.text;
  let lines, lexical, declarations, blocks, structure, calls, embeddedCalls;
  const analysis = {
    lineOffset(line) {
      if (!Number.isInteger(line) || line < 1)
        return -1;
      lines = lines ?? sourceLines(text);
      return lines.lf[line - 1] ?? -1;
    },
    positionAt(offset) {
      lines = lines ?? sourceLines(text);
      return positionInSource(text, lines.all, offset);
    },
    get lexical() {
      return lexical = lexical ?? tokenizeInspection(text);
    },
    get declarations() {
      if (!declarations) {
        declarations = objectDeclarations(text, this.lexical.tokens);
        cache.declarationScans = (cache.declarationScans ?? 0) + 1;
      }
      return declarations;
    },
    get blocks() {
      return blocks = blocks ?? declarationBlocks(this.declarations);
    },
    get structure() {
      return structure = structure ?? tokenStructure(this.lexical.tokens);
    },
    get calls() {
      return calls = calls ?? inspectionCalls(this.lexical.tokens, this.structure);
    },
    get embeddedCalls() {
      return embeddedCalls = embeddedCalls ?? this.lexical.interpolations.map(stream => callChains(stream));
    }
  };
  cache.revision = revision;
  cache.analysis = analysis;
  return analysis;
}

function afterControlHeader(tokens) {
  let depth = 0;
  for (let i = tokens.length - 1; i >= 0; --i) {
    const value = tokens[i].value;
    if (value === ")")
      ++depth;
    else if (value === "(" && --depth === 0)
      return controlHeaders.has(tokens[i - 1]?.value) && ![".", "?."].includes(tokens[i - 2]?.value);
  }
  return false;
}

// Mirror preview_admission.py's lexical boundaries; this scanner only locates
// declarations, not what a preview is allowed to run. Keep UTF-16 offsets
// for Qt's columns and leave the original bytes/line breaks alone.
function sourceTokens(text, interpolations = []) {
  const token = /\/\/[^\r\n]*|\/\*[\s\S]*?\*\/|"(?:\\[\s\S]|[^"\\])*"|'(?:\\[\s\S]|[^'\\])*'|\s+|===|!==|==|!=|=>|>>>?=|<<=|\*\*=|&&=|\|\|=|\?\?=|[+*/%&|^\-]=|\+\+|--|\?\.(?![0-9])|\?\?|&&|\|\||\.\.\.|[A-Za-z_$\u0080-\uffff][\w$\u0080-\uffff]*|0[xX][\da-fA-F]+|0[bB][01]+|0[oO][0-7]+|(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?|[^]/g;
  const regexp = /^\/(?:\\[^\r\n]|\[(?:\\[^\r\n]|[^\]\\\r\n])*\]|[^/\[\\\r\n])+\/[A-Za-z]*/;
  const regexpAfter = new Set(["(", "[", "{", ":", ",", "return", "throw", "case", "else", "do", "yield", "typeof", "void", "delete",
    "?", "=>", "!", "~", ";", "=", "&&", "||", "??", "in", "instanceof", "+", "-", "*", "/", "%", "&", "|", "^", "<", ">"]);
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
        const expression = [];
        if (!scan(expression, true))
          return false;
        interpolations.push(expression);
      } else {
        advance(offset + (text.startsWith("\r\n", offset) ? 2 : 1));
      }
    }
    return false;
  }

  function scan(output, interpolation) {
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
        value = "<template>";
      } else {
        if (raw === '"' || raw === "'" || raw === "\\" || (raw === "/" && text[offset + 1] === "*"))
          return false;
        if (raw === "/" || raw === "/=") {
          const match = regexp.exec(text.slice(offset));
          // A slash after a closing brace could follow either a block or
          // an expression. Without proof, leave the file as written rather
          // than splice a wrapper into what might be a regexp literal.
          if (match && previous === "}")
            return false;
          const member = [".", "?."].includes(output[output.length - 2]?.value);
          if (match && (!previous || (!member && (regexpAfter.has(previous) || previous.endsWith("="))) ||
              (previous === ")" && afterControlHeader(output)))) {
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
      output.push(Object.assign(location, {value, end: offset}));
    }
    return !interpolation;
  }

  return scan(tokens, false) ? tokens : [];
}

// Cross-language receipt key: preview_admission.declaration_key. The type
// token starts here even when the line marker begins at `component`.
function declarationKey(file, line, column) {
  return `${file}:${line}:${column}`;
}

function objectDeclarations(text, tokens = sourceTokens(text)) {
  // Never redeclare a name already used by the source.
  if (tokens.some(token => token.value === "__pgLoc" || token.value === "__pgDeclaration"))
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
        const typeToken = tokens[start];
        if (tokens[start - 3]?.value === "component")
          start -= 3;
        declaration = {type, line: tokens[start].line, endLine,
          typeLine: typeToken.line, typeColumn: typeToken.column - Number(typeToken.line === 1 && text.startsWith("\uFEFF")),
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
  const interpolations = [];
  const tokens = sourceTokens(text, interpolations);
  if (!file.endsWith(".qml") || !canMark(tokens, interpolations))
    return {text, lines: Object.create(null)};
  const declarations = objectDeclarations(text, tokens);
  const ids = sourceIds(tokens, declarations);
  let argument = "name";
  while (ids.includes(argument))
    argument += "_";
  const cases = ids.map(name => `case ${JSON.stringify(name)}: return ${name};`).join(" ");
  const edits = [];
  const sites = sourceCallSites(text, tokens, interpolations, declarations);
  for (const object of declarations) {
    if (!object.markable)
      continue;
    const location = JSON.stringify(`${file}:${object.line}`);
    const key = JSON.stringify(declarationKey(file, object.typeLine, object.typeColumn));
    const slots = [];
    for (const site of sites.filter(site => site.owner === object)) {
      for (const call of recordedCalls(site.stream, site.chain)) {
        const key = callKey(text, file, site.stream, call);
        slots.push(`${JSON.stringify(key)}: null, ${JSON.stringify("!" + key)}: false`);
      }
      for (const edit of callEdits(text, file, site.stream, site.chain))
        edits.push(edit);
    }
    // Predeclare our own data slots: no inherited setter can intercept a
    // write. The hit bit is separate so even undefined is a real result.
    const marker = ` property string __pgLoc: ${location}; readonly property string __pgDeclaration: ${key}; function __pgId(${argument}) { switch (${argument}) { ${cases} } } `
      + `readonly property var __pgCalls: ({${slots.join(", ")}}); function __pgCall(key, value) { __pgCalls[key] = value; __pgCalls["!" + key] = true; return value } `
      + `function __pgOptional(value, branch) { return value === null || value === void 0 ? void 0 : branch(value) } `;
    edits.push({offset: object.offset, line: object.braceLine, column: object.column, phase: "marker", order: 0, insert: marker});
  }
  return insertMarkers(text, edits);
}

function canMark(tokens, interpolations) {
  return tokens.length > 0 && ![tokens, ...interpolations].some(stream => stream.some((token, i) =>
    markerNames.has(token.value) || (token.value === "with" && stream[i + 1]?.value === "(" && ![".", "?."].includes(stream[i - 1]?.value))));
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

// Walk postfix expressions without attempting to evaluate or parse statements.
// Each entry owns one contiguous chain, including the tail after an optional
// segment. Groups end the chain, just as they do in ECMAScript.
function callChains(tokens, structure = tokenStructure(tokens)) {
  const {close, parent} = structure;
  const ends = new Map();
  const chains = [];
  const at = i => tokens[i]?.value;
  for (let i = 0; i < tokens.length; ++i) {
    const value = at(i);
    const before = at(i - 1);
    const optional = before === "?.";
    const dot = optional || before === ".";
    const base = ends.get(i - (dot ? 2 : 1));
    if (dot && base && identifier.test(value)) {
      if (optional)
        base.guards.push(i - 1);
      base.end = i;
      ends.set(i, base);
      continue;
    }
    if (["(", "["].includes(value) && close.has(i)) {
      const end = close.get(i);
      const first = base?.start;
      const prev = at(first - 1);
      const following = at(end + 1);
      const declaration = ["function", "signal"].includes(prev) || ["{", "=>"].includes(following)
        || (following === ":" && ["function", "signal"].includes(at(first - 2)));
      if (base && !declaration) {
        if (optional) {
          base.guards.push(i - 1);
          base.optionalInvocation = base.optionalInvocation || value === "(";
        }
        if (value === "(" && !base.construct && !["super", "import"].includes(at(first)))
          base.calls.push({start: first, name: i - (optional ? 2 : 1), open: i, end});
        base.end = end;
        ends.set(end, base);
        continue;
      }
      const control = ["if", "for", "while", "switch", "with", "catch", "function", "signal"].includes(before);
      if (!base && !dot && !control && !["=>", "{"].includes(following))
        ends.set(end, {start: i, end, calls: [], guards: [], construct: before === "new"});
      continue;
    }
    if (value === "<template>" && base && !dot && tokens[i].line === tokens[i - 1].line) {
      // In particular, don't place a wrapper between a chain and its tag.
      base.tagged = true;
      base.end = i;
      ends.set(i, base);
      continue;
    }
    if (identifier.test(value) && (!keywords.has(value) || ["this", "super"].includes(value)) && !dot
        || numericLiteral.test(value) || ["<template>", "<literal>"].includes(value) || /^["']/.test(value)) {
      ends.set(i, {start: i, end: i, calls: [], guards: [], construct: before === "new"});
    }
  }
  for (const [end, chain] of ends)
    if (end === chain.end && chain.calls.length && parent[chain.start] === parent[end])
      chains.push(chain);
  return chains;
}

function declarationRanges(text, tokens, declarations) {
  const {close} = tokenStructure(tokens);
  const open = new Map();
  for (let i = 0; i < tokens.length; ++i)
    if (tokens[i].value === "{")
      open.set(tokens[i].end, i);
  return declarations.map(row => ({row, end: tokens[close.get(open.get(row.offset))]?.offset ?? text.length}));
}

function declarationForOffset(ranges, offset) {
  let owner;
  for (const {row, end} of ranges)
    if (row.offset <= offset && offset < end)
      owner = row;
  return owner;
}

function sourceCallSites(text, tokens, interpolations, declarations) {
  const ranges = declarationRanges(text, tokens, declarations);
  const sites = [];
  for (const stream of [tokens, ...interpolations])
    for (const chain of callChains(stream)) {
      const owner = declarationForOffset(ranges, stream[chain.start].offset);
      if (owner?.markable)
        sites.push({owner, stream, chain});
    }
  return sites;
}

function callKey(text, file, tokens, call) {
  const start = tokens[call.start];
  const open = tokens[call.open];
  // Chains share a start, and an inline use may inherit calls from another
  // file. Include both the original start and the arguments' opening token.
  return callResultKey(text, file, {callLine: start.line, callColumn: start.column, argsLine: open.line, argsColumn: open.column});
}

function callResultKey(text, file, part) {
  const bom = line => Number(line === 1 && text.startsWith("\uFEFF"));
  return `${file}:${part.callLine}:${part.callColumn - bom(part.callLine)}:${part.argsLine}:${part.argsColumn - bom(part.argsLine)}`;
}

function needsOptionalReference(tokens, chain) {
  const {close} = tokenStructure(tokens);
  let start = chain.start;
  let end = chain.end;
  while (tokens[start - 1]?.value === "(" && close.get(start - 1) === end + 1) {
    --start;
    ++end;
  }
  return tokens[start - 1]?.value === "delete" ||
    (start !== chain.start && ["(", "?.", "<template>"].includes(tokens[end + 1]?.value));
}

function canGuardChain(tokens, chain) {
  const guard = chain.guards[0];
  // Moving an expression under a continuation is only safe when it does not
  // rely on its present execution context. Do not turn an optional method
  // invocation into a detached call or substitute Reflect.apply for it.
  return guard !== undefined && chain.guards.length === 1 && !chain.optionalInvocation && !chain.tagged
    && !needsOptionalReference(tokens, chain) && tokens[chain.start].value !== "super"
    && !tokens.slice(guard, chain.end + 1).some(token => ["eval", "yield", "await", "super", "<template>"].includes(token.value));
}

function recordedCalls(tokens, chain) {
  const guard = chain.guards[0];
  const guarded = canGuardChain(tokens, chain);
  return chain.calls.filter(call => tokens[call.start].value !== "eval" && (guard === undefined || call.open < guard || guarded));
}

// At a shared offset, finish the expression on the left before opening the
// one on the right. Width orders nested wrappers within either phase only.
const editPhases = {marker: 0, close: 1, continuation: 2, open: 3, receiver: 4};

function callEdits(text, file, tokens, chain) {
  const edits = [];
  const first = tokens[chain.start];
  const guard = chain.guards[0];
  const end = tokens[chain.end];
  const endAt = token => ({offset: token.end, line: token.line, column: token.column + token.end - token.offset});
  const edit = (location, phase, order, insert) => ({offset: location.offset, line: location.line, column: location.column, phase, order, insert});
  const calls = recordedCalls(tokens, chain);
  const guarded = guard !== undefined && calls.some(call => call.open > guard);
  if (guarded) {
    edits.push(edit(first, "open", -(end.end - first.offset) - 0.5, "__pgOptional("));
    edits.push(edit(tokens[guard], "continuation", 0, ", __pgReceiver => "));
    edits.push(edit(tokens[guard], "receiver", 0, "__pgReceiver"));
    edits.push(edit(endAt(end), "close", end.end - first.offset + 0.5, ")"));
  }
  for (const call of calls) {
    const begin = guarded && call.open > guard ? tokens[guard] : first;
    const close = tokens[call.end];
    const length = close.end - begin.offset;
    edits.push(edit(begin, "open", -length, `__pgCall(${JSON.stringify(callKey(text, file, tokens, call))}, `));
    edits.push(edit(endAt(close), "close", length, ")"));
  }
  return edits;
}

function insertMarkers(text, edits) {
  const lines = Object.create(null);
  let result = "";
  let offset = 0;
  edits.sort((left, right) => left.offset - right.offset || editPhases[left.phase] - editPhases[right.phase] || left.order - right.order);
  for (const edit of edits) {
    const spans = lines[edit.line] ?? (lines[edit.line] = []);
    spans.push({column: edit.column, length: edit.insert.length});
    result += text.slice(offset, edit.offset) + edit.insert;
    offset = edit.offset;
  }
  return {text: result + text.slice(offset), lines};
}

function callPart(text, tokens, call, binding = null) {
  const first = tokens[call.start];
  const name = tokens[call.name];
  const open = tokens[call.open];
  return {kind: "call", start: first.offset, end: tokens[call.end].end, argsStart: open.offset,
    callLine: first.line, callColumn: first.column,
    argsLine: open.line, argsColumn: open.column, chain: [text.slice(first.offset, name.end)], binding,
    ownerOffset: call.start < call.name && memberStart(tokens, call.name) === call.start ? tokens[call.name - 2].offset : null};
}

function callForBinding(binding, calls, tokens, close) {
  if (!binding || binding.handler)
    return null;
  let first = binding.colon + 1;
  let end = binding.rhsEnd - 1;
  while (tokens[first]?.value === "(" && close.get(first) === end) {
    ++first;
    --end;
  }
  return calls.find(call => call.start === first && call.end === end) ?? null;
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

function scriptAt(tokens, {close, parent}, object, target, binding) {
  for (let i = object + 1; i < target; ++i) {
    if (tokens[i].value !== "function" || parent[i] !== object || !identifier.test(tokens[i + 1]?.value ?? ""))
      continue;
    const params = i + 2;
    const endParams = close.get(params);
    if (tokens[params]?.value !== "(" || endParams === undefined)
      continue;
    let body = endParams + 1;
    if (tokens[body]?.value === ":") {
      ++body;
      while ([".", "<", ">"].includes(tokens[body]?.value) || identifier.test(tokens[body]?.value ?? ""))
        ++body;
    }
    if (tokens[body]?.value === "{" && close.get(body) >= target)
      return {first: [":", "=", "return"].includes(tokens[i - 1]?.value) ? i : i + 1, end: close.get(body) + 1};
  }
  if (!binding || target <= binding.colon || target >= binding.rhsEnd)
    return null;
  const first = binding.colon + 1;
  const leading = tokens[first]?.value;
  const arrow = tokens[(leading === "(" ? close.get(first) ?? first : first) + 1]?.value === "=>";
  // Legacy handlers can receive parameters not present in their source.
  if (binding.handler && leading !== "function" && !arrow)
    return null;
  return {first, end: binding.rhsEnd};
}

function mayBindName(tokens, {close, parent}, script, name) {
  if (!script)
    return true;
  const {first, end} = script;
  const at = i => tokens[i]?.value;
  const contains = (start, stop) => tokens.slice(start, stop).some(token => token.value === name);
  for (let i = first; i < end; ++i) {
    const value = at(i);
    if ([".", "?."].includes(at(i - 1)))
      continue;
    if ((value === "function" && at(i + (at(i + 1) === "*" ? 2 : 1)) === name) ||
        (value === "class" && at(i + 1) === name) || (value === "=>" && at(i - 1) === name))
      return true;
    if (value === "(" && close.has(i)) {
      const stop = close.get(i);
      const following = at(stop + 1);
      const previous = at(i - 1);
      const blockParameters = following === "{" && (previous === "catch" || !controlHeaders.has(previous));
      const typedFunction = following === ":" && (previous === "function" || at(i - 2) === "function");
      if ((following === "=>" || blockParameters || typedFunction) && contains(i + 1, stop))
        return true;
    }
    if (!["let", "const", "var"].includes(value))
      continue;
    // Include destructuring and subsequent declarators. Nested initializers
    // don't terminate the declaration; nested binders are scanned separately.
    for (let start = i + 1; start < end;) {
      if (at(start) === name || (["{", "["].includes(at(start)) && contains(start + 1, close.get(start) ?? end)))
        return true;
      if (!identifier.test(at(start) ?? "") && !["{", "["].includes(at(start)))
        break;
      let next = (close.get(start) ?? start) + 1;
      if (at(next) === "=")
        for (++next; next < end && parent[next] === parent[i] && ![",", ";"].includes(at(next)); ++next)
          next = close.get(next) ?? next;
      if (at(next) !== "," || parent[next] !== parent[i])
        break;
      start = next + 1;
    }
  }
  return false;
}

function tokenizeInspection(text) {
  const interpolations = [];
  const tokens = sourceTokens(text, interpolations);
  return {tokens, interpolations};
}

function declarationBlocks(declarations) {
  return new Set(declarations.map(row => row.offset));
}

function inspectionCalls(tokens, structure) {
  return [].concat(...callChains(tokens, structure).map(chain => chain.calls));
}

function partAt(text, line, column, analysis) {
  const {tokens, interpolations} = analysis?.lexical ?? tokenizeInspection(text);
  const index = tokens.findIndex(token => token.line === line && token.column <= column && column < token.column + token.end - token.offset);
  for (let i = 0; i < interpolations.length; ++i) {
    const stream = interpolations[i];
    for (const chain of analysis?.embeddedCalls[i] ?? callChains(stream))
      for (const call of chain.calls) {
        const token = stream[call.name];
        if (identifier.test(token.value) && token.line === line && token.column <= column && column < token.column + token.value.length)
          return callPart(text, stream, call);
      }
  }
  if (index < 0)
    return null;
  const token = tokens[index];
  const value = token.value;
  const structure = analysis?.structure ?? tokenStructure(tokens);
  const declarations = analysis?.blocks ?? declarationBlocks(objectDeclarations(text, tokens));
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
  const calls = analysis?.calls ?? inspectionCalls(tokens);
  const pack = (kind, first, end, chain = [], relatedBinding = null) => ({kind, start: tokens[first].offset,
    end: tokens[end - 1].end, chain, binding: relatedBinding, ownerOffset: chain.length > 1 ? tokens[index - 2].offset : null});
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
    return Object.assign(pack("literal", first, end, [], related ? binding : null), {
      literalTokens: tokens.slice(first, end).map(entry => entry.value)
    });
  }
  if (!identifier.test(value) || keywords.has(value))
    return null;
  const called = calls.find(call => call.name === index);
  if (called) {
    const related = callForBinding(binding, calls, tokens, structure.close) === called;
    const part = callPart(text, tokens, called, related ? binding : null);
    const start = memberStart(tokens, index);
    if (start === called.start)
      part.chain = tokens.slice(start, index + 1).filter((_, i) => i % 2 === 0).map(row => row.value);
    return part;
  }
  const first = memberStart(tokens, index);
  if (first < 0 || ["component", "function", "new", "signal", "property"].includes(tokens[first - 1]?.value))
    return null;
  let tail = index + 1;
  while ([".", "?."].includes(tokens[tail]?.value) && identifier.test(tokens[tail + 1]?.value ?? ""))
    tail += 2;
  if (tokens[tail]?.value === "{" || (after === ":" && !onBindingName && tokens[structure.parent[index]]?.value === "{" && ["{", ","].includes(before)))
    return null;
  const chain = tokens.slice(first, index + 1).filter((_, i) => i % 2 === 0).map(row => row.value);
  if (onBindingName) {
    if (binding.handler)
      return null;
    const part = pack("binding", first, index + 1, chain, binding);
    const result = callForBinding(binding, calls, tokens, structure.close);
    if (result && index === binding.colon - 1)
      part.resultCall = callPart(text, tokens, result, binding);
    return part;
  }
  if (binding?.type && index < binding.start)
    return null;
  if (after === "(" || (after === "?." && tokens[index + 2]?.value === "("))
    return null;
  const scope = scriptAt(tokens, structure, objectBlock, first, binding);
  return Object.assign(pack("chain", first, index + 1, chain), {lexicalUnproven: mayBindName(tokens, structure, scope, chain[0])});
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
