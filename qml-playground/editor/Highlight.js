.pragma library

const jsKeywords = new Set(("as async await break case catch class const continue debugger default delete do else export extends false finally for from function if import in instanceof let new null of return static super switch this throw true try typeof undefined var void while with yield").split(" "));
const qmlKeywords = new Set(["component", "enum", "on", "pragma", "property", "readonly", "required", "signal"]);
const controlHeaders = new Set(["if", "for", "while", "switch", "with", "catch"]);
const expressionKeywords = new Set(["await", "case", "delete", "else", "do", "in", "instanceof", "new", "of", "return", "throw", "typeof", "void", "yield"]);
const word = /[A-Za-z_$\u0080-\uffff][\w$\u0080-\uffff]*/y;
const number = /(?:0[xX][0-9a-fA-F](?:_?[0-9a-fA-F])*n?|0[bB][01](?:_?[01])*n?|0[oO][0-7](?:_?[0-7])*n?|(?:\d(?:_?\d)*n|(?:\d(?:_?\d)*(?:\.(?:\d(?:_?\d)*)?)?|\.\d(?:_?\d)*)(?:[eE][+-]?\d(?:_?\d)*)?))/y;
const regexp = /\/(?:\\.|\[(?:\\.|[^\]\\])*\]|[^/[\\])+\/[A-Za-z]*/y;
const operator = /(?:===|!==|>>>?=?|<<=?|\*\*=?|&&=?|\|\|=?|\?\?=?|\?\.(?!\d)|=>|\.\.\.|\+\+|--|[=+*/%&|^!<>\-]=|[{}[\]().,;:?!~+*/%&|^=<>\-])/y;
const escape = /\\(?:u\{[\da-fA-F]+\}|u[\da-fA-F]{4}|x[\da-fA-F]{2}|.|$)/y;
const space = /\s+/y;
const roleForKind = {
  plain: "mOnSurface",
  keyword: "mPrimary",
  type: "mTertiary",
  property: "mSecondary",
  id: "mSecondary",
  jsonKey: "mSecondary",
  string: "mError",
  escape: "mTertiary",
  template: "mStandout",
  templateDelimiter: "mTertiary",
  regex: "mError",
  number: "mStandout",
  comment: "mOnSurfaceVariant",
  operator: "mTertiary"
};

function modeFor(path) {
  const extension = /\.(qml|m?js|json)$/i.exec(path)?.[1].toLowerCase();
  return extension === "mjs" ? "js" : extension ?? "";
}

function matchAt(pattern, text, start) {
  pattern.lastIndex = start;
  return pattern.exec(text)?.[0] ?? "";
}

function scanLine(text, previous, mode) {
  // Each stack entry describes a lexical enclosure, not a syntax tree. Keep
  // positions out of the state so an unchanged suffix can be reused as-is.
  const stack = previous ? previous.stack.slice() : [];
  let blockComment = previous?.blockComment ?? false;
  let last = previous?.last ?? "";
  let canStartExpression = previous?.canStartExpression ?? true;
  let idValue = previous?.idValue ?? false;
  let memberStart = previous?.memberStart ?? false;
  const conditionals = previous ? previous.conditionals.slice() : [];
  let propertyDeclaration = previous?.propertyDeclaration ?? false;
  let qmlImport = false;
  let sawCode = false;
  const tokens = [];
  let i = 0;

  function top() {
    return stack[stack.length - 1];
  }

  function emit(end, kind, tag = "", extra = {}) {
    tokens.push(Object.assign({start: i, end, kind, tag}, extra));
    i = end;
  }

  function significant(tag, expression, member = false) {
    last = tag;
    canStartExpression = expression;
    memberStart = member;
    idValue = false;
    sawCode = true;
  }

  function quoted(kind, quote) {
    const opener = tokens.length;
    let end = i + 1;
    while (end < text.length) {
      const ch = text[end];
      if (ch === "\\") {
        emit(end, kind, opener === tokens.length ? "<string>" : "");
        emit(end + matchAt(escape, text, end).length, "escape");
        end = i;
      } else if (ch === quote) {
        ++end;
        break;
      } else {
        ++end;
      }
    }
    if (end > i)
      emit(end, kind, opener === tokens.length ? "<string>" : "");
    if (mode === "json" && memberStart && top() === "object") {
      for (let index = opener; index < tokens.length; ++index) {
        if (tokens[index].kind === "string")
          tokens[index].colonKind = "jsonKey";
      }
    }
    significant("<value>", false);
  }

  while (i < text.length) {
    const ch = text[i];
    if (blockComment || text.startsWith("/*", i)) {
      const end = text.indexOf("*/", blockComment ? i : i + 2);
      blockComment = end === -1;
      emit(blockComment ? text.length : end + 2, "comment");
    } else if (top() === "template") {
      if (ch === "\\") {
        emit(i + matchAt(escape, text, i).length, "escape");
      } else if (text.startsWith("${", i)) {
        emit(i + 2, "templateDelimiter", "${");
        stack.push("interpolation");
        significant("${", true);
      } else if (ch === "`") {
        emit(i + 1, "template", "`");
        stack.pop();
        significant("<value>", false);
      } else {
        let end = i + 1;
        while (end < text.length && !"`\\".includes(text[end]) && !text.startsWith("${", end))
          ++end;
        emit(end, "template");
      }
    } else if (text.startsWith("//", i)) {
      emit(text.length, "comment");
    } else if (ch === '"' || ch === "'") {
      quoted("string", ch);
    } else if (mode !== "json" && ch === "`") {
      emit(i + 1, "template", "`");
      stack.push("template");
      significant("`", false);
    } else {
      const whitespace = matchAt(space, text, i);
      if (whitespace) {
        i += whitespace.length;
        continue;
      }
      const literal = matchAt(number, text, i);
      if (literal) {
        emit(i + literal.length, "number", "<number>");
        significant("<value>", false);
        continue;
      }
      const identifier = matchAt(word, text, i);
      if (identifier) {
        const qml = mode === "qml";
        const typeName = qml && /^[A-Z]/.test(identifier);
        const qmlMember = qml && top() === "qml" && (memberStart || propertyDeclaration || !sawCode && !canStartExpression);
        const objectMember = mode !== "json" && top() === "object" && memberStart;
        const colonKind = qmlMember || objectMember ? "property" : "";
        const declaresId = qml && idValue;
        const idKey = qmlMember && identifier === "id";
        const keyword = mode === "json" ? ["true", "false", "null"].includes(identifier)
          : jsKeywords.has(identifier) || qml && qmlKeywords.has(identifier);
        const knownType = typeName && (qmlImport || last === "property" || last === "as" || last === "<list>");
        const kind = knownType ? "type" : keyword ? "keyword" : "plain";
        if (qml && identifier === "import" && !sawCode)
          qmlImport = true;
        const tag = idKey ? "<id-key>" : typeName ? "<type>" : keyword ? identifier : "<identifier>";
        emit(i + identifier.length, kind, tag, {identifier, colonKind, declaresId, typeName});
        const next = qml && identifier === "list" && last === "property" ? "<property-list>" : tag;
        if (qml && top() === "qml" && identifier === "property" && qmlMember)
          propertyDeclaration = true;
        significant(next, expressionKeywords.has(identifier));
        continue;
      }
      const slash = mode !== "json" && ch === "/" && canStartExpression ? matchAt(regexp, text, i) : "";
      if (slash) {
        emit(i + slash.length, "regex", "<regex>");
        significant("<value>", false);
        continue;
      }
      const op = matchAt(operator, text, i);
      if (!op) {
        emit(i + 1, "plain", "<other>");
        significant("<value>", false);
        continue;
      }

      const before = last;
      let kind = "operator";
      let next = op;
      let expression = ![".", "?.", "++", "--", ")", "]", "}"].includes(op);
      let member = false;
      if (op === "{") {
        const qmlObject = mode === "qml" && before === "<type>";
        const objectLiteral = mode === "json" || canStartExpression && before !== "=>"
          && !["", ";", "{", "}", "else", "do", "<control>", "<block>", "<statement-colon>"].includes(before)
          && !(before === ":" && top() === "qml");
        stack.push(qmlObject ? "qml" : objectLiteral ? "object" : "block");
        member = qmlObject || objectLiteral;
      } else if (op === "}") {
        if (top() === "interpolation") {
          kind = "templateDelimiter";
          stack.pop();
        } else if (["qml", "object", "block"].includes(top())) {
          const closed = stack.pop();
          expression = closed === "block";
          next = expression ? "<block>" : op;
          member = top() === "qml";
        }
      } else if (op === "(") {
        stack.push(controlHeaders.has(before) ? "control" : "paren");
      } else if (op === ")" && ["control", "paren"].includes(top())) {
        expression = stack.pop() === "control";
        next = expression ? "<control>" : op;
      } else if (op === "[") {
        stack.push("array");
      } else if (op === "]" && top() === "array") {
        stack.pop();
      } else if (op === ",") {
        member = top() === "object";
      } else if (op === ";") {
        member = top() === "qml";
        qmlImport = false;
      } else if (op === "<" && before === "<property-list>") {
        next = "<list>";
      } else if (op === "?") {
        conditionals.push(stack.length);
      } else if (op === ":") {
        if (conditionals[conditionals.length - 1] === stack.length)
          conditionals.pop();
        else if (top() !== "object" && top() !== "qml")
          next = "<statement-colon>";
      }
      while (conditionals.length && conditionals[conditionals.length - 1] > stack.length)
        conditionals.pop();
      if ([":", ";", "{", "}"].includes(op))
        propertyDeclaration = false;
      emit(i + op.length, kind, op);
      significant(next, expression, member);
      idValue = op === ":" && before === "<id-key>";
    }
  }
  const state = {stack, blockComment, last, canStartExpression, idValue, memberStart, conditionals, propertyDeclaration};
  return {text, tokens, state, stateKey: JSON.stringify(state)};
}

// The line-aligned prefix/suffix diff can read the snapshot but does not lex
// it. Only a changed interval and any downstream state changes are scanned.
function analyze(text, mode, previous) {
  if (previous?.mode === mode && previous.text === text)
    return previous;
  if (!mode)
    return {text, mode, rows: [], offsets: [], scanned: 0};
  const parts = text.split(/(\r\n|[\n\r\u2028\u2029])/);
  const lines = [];
  const offsets = [];
  let offset = 0;
  for (let part = 0; part < parts.length; part += 2) {
    lines.push(parts[part]);
    offsets.push(offset);
    offset += parts[part].length + (parts[part + 1]?.length ?? 0);
  }
  const old = previous?.mode === mode ? previous.rows : [];
  let prefix = 0;
  while (prefix < lines.length && prefix < old.length && lines[prefix] === old[prefix].text)
    ++prefix;
  let suffix = 0;
  while (suffix < lines.length - prefix && suffix < old.length - prefix
         && lines[lines.length - 1 - suffix] === old[old.length - 1 - suffix].text)
    ++suffix;

  const rows = old.slice(0, prefix);
  let scanned = 0;
  for (let index = prefix; index < lines.length; ++index) {
    const state = rows[index - 1]?.state;
    const oldIndex = index - lines.length + old.length;
    if (index >= lines.length - suffix && rows[index - 1]?.stateKey === old[oldIndex - 1]?.stateKey) {
      for (let tail = oldIndex; tail < old.length; ++tail)
        rows.push(old[tail]);
      break;
    }
    rows.push(scanLine(lines[index], state, mode));
    ++scanned;
  }
  return {text, mode, rows, offsets, scanned};
}

// Call only after the revision settles, never from analyze(). The declarations
// come from the same tolerant cache as paint, not the inspection scanner.
function declaredIds(analysis) {
  const ids = new Set();
  if (analysis.mode === "qml") {
    for (const row of analysis.rows) {
      for (const token of row.tokens) {
        if (token.declaresId)
          ids.add(token.identifier);
      }
    }
  }
  return ids;
}

function rowSpans(analysis, index, ids) {
  const row = analysis.rows[index];
  if (!row)
    return [];
  // Resolve next-token classifications backwards. A change to the first
  // token of a later line need not invalidate or re-lex any preceding line.
  let next = "";
  const spans = [];
  for (let i = row.tokens.length - 1; i >= 0; --i) {
    const token = row.tokens[i];
    if ((token.colonKind || token.typeName) && !next) {
      for (let tail = index + 1; tail < analysis.rows.length && !next; ++tail)
        next = analysis.rows[tail].tokens.find(following => following.tag)?.tag ?? "";
    }
    let kind = token.kind;
    if (token.colonKind && next === ":")
      kind = token.colonKind;
    else if (token.typeName && next === "{")
      kind = "type";
    else if (kind === "plain" && token.identifier && ids?.has(token.identifier))
      kind = "id";
    spans.push({start: token.start, end: token.end, kind});
    if (token.tag)
      next = token.tag;
  }
  return spans.reverse();
}

function luminance(ink) {
  function linearize(channel) {
    return channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4;
  }
  return 0.2126 * linearize(ink.r) + 0.7152 * linearize(ink.g) + 0.0722 * linearize(ink.b);
}

function contrast(ink, surface) {
  const a = luminance(ink);
  const b = luminance(surface);
  return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
}

function contrastingInk(ink, plain, surface) {
  function channel(start, end, fraction) {
    return Math.round((start + (end - start) * fraction) * 255) / 255;
  }

  for (let step = 0; step < 32; ++step) {
    const t = step / 32;
    const mixed = Qt.rgba(channel(ink.r, plain.r, t), channel(ink.g, plain.g, t), channel(ink.b, plain.b, t), 1);
    if (contrast(mixed, surface) >= 4.5)
      return mixed;
  }
  return plain;
}

function palette(theme) {
  const plain = theme.mOnSurface;
  const surface = theme.mSurface;
  const inks = {mOnSurface: plain};
  const colours = {};
  for (const [kind, role] of Object.entries(roleForKind)) {
    inks[role] = inks[role] ?? contrastingInk(theme[role], plain, surface);
    colours[kind] = inks[role];
  }
  return colours;
}
