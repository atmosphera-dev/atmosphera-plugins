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
const schemes = {
  rich: {
    groups: [
      {kinds: ["plain"], roles: ["mOnSurface"]},
      {kinds: ["comment"], roles: ["mOnSurfaceVariant"]},
      {kinds: ["keyword"], roles: ["mPrimary", "mSecondary", "mTertiary"]},
      {kinds: ["type", "operator", "escape", "templateDelimiter"], roles: ["mTertiary", "mPrimary", "mSecondary"]},
      {kinds: ["property", "id", "jsonKey"], roles: ["mSecondary", "mTertiary", "mPrimary"]},
      {kinds: ["string", "regex"], roles: ["mError", "mStandout"]},
      {kinds: ["number", "template"], roles: ["mStandout", "mError"]}
    ],
    bold: ["keyword"], slanted: ["comment"]
  },
  balanced: {
    groups: [
      {kinds: ["plain", "operator", "keyword", "templateDelimiter"], roles: ["mOnSurface"]},
      {kinds: ["comment"], roles: ["mOnSurfaceVariant"]},
      {kinds: ["type", "id"], roles: ["mPrimary", "mTertiary", "mSecondary"]},
      {kinds: ["property", "jsonKey"], roles: ["mTertiary", "mSecondary", "mPrimary"]},
      {kinds: ["string", "template", "number", "regex", "escape"], roles: ["mStandout", "mSecondary", "mTertiary"]}
    ],
    bold: ["keyword", "templateDelimiter", "type", "escape"], slanted: ["comment"]
  },
  simple: {
    groups: [
      {kinds: ["plain", "property", "id", "jsonKey", "operator", "templateDelimiter", "keyword"], roles: ["mOnSurface"]},
      {kinds: ["comment"], roles: ["mOnSurfaceVariant"]},
      {kinds: ["type"], roles: ["mPrimary", "mTertiary", "mSecondary"]},
      {kinds: ["string", "template", "number", "regex", "escape"], roles: ["mStandout", "mTertiary", "mSecondary"]}
    ],
    bold: ["keyword", "escape"], slanted: ["comment"]
  }
};

function schemeName(value) {
  return Object.prototype.hasOwnProperty.call(schemes, value) ? value : "rich";
}

function schemeStyle(value) {
  return schemes[schemeName(value)];
}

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
  let bindingPath = previous?.bindingPath ?? "";
  const conditionals = previous ? previous.conditionals.slice() : [];
  let declaration = previous?.declaration ?? "";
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
    bindingPath = "";
    sawCode = true;
  }

  function atQmlMember() {
    return mode === "qml" && top() === "qml" && conditionals[conditionals.length - 1] !== stack.length
      && (memberStart || !!declaration || !sawCode && !canStartExpression && last !== "." && last !== "?.");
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
        const qmlMember = atQmlMember();
        const objectMember = mode !== "json" && top() === "object" && memberStart;
        const colonKind = objectMember ? "property" : "";
        const declaresId = qml && idValue;
        const keyword = mode === "json" ? ["true", "false", "null"].includes(identifier)
          : jsKeywords.has(identifier) || qml && qmlKeywords.has(identifier);
        const knownType = typeName && (qmlImport || last === "property" || last === "as" || last === "<list>");
        const modifier = qmlMember && ["default", "readonly", "required"].includes(identifier);
        const pathName = bindingPath === "dot" || qmlMember && !declaration && !modifier;
        const idKey = pathName && bindingPath !== "dot" && identifier === "id";
        const kind = declaration === "name" ? "property" : knownType ? "type" : keyword ? "keyword" : "plain";
        if (qml && identifier === "import" && !sawCode)
          qmlImport = true;
        const tag = typeName ? "<type>" : keyword ? identifier : "<identifier>";
        const qmlBinding = pathName ? "name" : "";
        emit(i + identifier.length, kind, tag, {identifier, colonKind, declaresId, typeName, qmlBinding});
        const next = qml && identifier === "list" && last === "property" ? "<property-list>" : tag;
        if (declaration === "type")
          declaration = next === "<property-list>" ? "list" : "name";
        else if (declaration === "list-type")
          declaration = "list-end";
        else if (declaration === "name")
          declaration = "";
        else if (identifier === "property" && qmlMember)
          declaration = "type";
        significant(next, expressionKeywords.has(identifier), modifier);
        bindingPath = idKey ? "id" : qmlBinding;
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
      let kind = "{}()[]".includes(op) ? "plain" : "operator";
      let next = op;
      let expression = ![".", "?.", "++", "--", ")", "]", "}"].includes(op);
      let member = false;
      let qmlBinding = "";
      const pathEnd = bindingPath === "name" || bindingPath === "id";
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
      } else if (op === "." && pathEnd) {
        qmlBinding = "dot";
      } else if (op === "?") {
        conditionals.push(stack.length);
      } else if (op === ":") {
        if (conditionals[conditionals.length - 1] === stack.length)
          conditionals.pop();
        else if (pathEnd)
          qmlBinding = "colon";
        else if (top() !== "object" && top() !== "qml")
          next = "<statement-colon>";
      }
      while (conditionals.length && conditionals[conditionals.length - 1] > stack.length)
        conditionals.pop();
      if (op === "<" && declaration === "list")
        declaration = "list-type";
      else if (op === ">" && declaration === "list-end")
        declaration = "name";
      else if (op === "." && (declaration === "name" || declaration === "list-end"))
        declaration = declaration === "name" ? "type" : "list-type";
      else
        declaration = "";
      const declaresIdValue = qmlBinding === "colon" && bindingPath === "id";
      emit(i + op.length, kind, op, {qmlBinding});
      significant(next, expression, member);
      idValue = declaresIdValue;
      if (qmlBinding === "dot")
        bindingPath = qmlBinding;
    }
  }
  const state = {stack, blockComment, last, canStartExpression, idValue, memberStart, bindingPath, conditionals, declaration};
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

function bindingContinues(analysis, index, path) {
  if (!path)
    return false;
  // Look only at the qualified name's tail. A later edit can change its colon
  // without re-lexing the unchanged prefix, just as for JS and JSON keys.
  for (let row = index + 1; row < analysis.rows.length; ++row) {
    for (const token of analysis.rows[row].tokens) {
      if (!token.tag)
        continue;
      if (path === "dot") {
        if (token.qmlBinding !== "name")
          return false;
      } else if (token.qmlBinding !== "dot") {
        return token.qmlBinding === "colon";
      }
      path = token.qmlBinding;
    }
  }
  return false;
}

function rowSpans(analysis, index, ids) {
  const row = analysis.rows[index];
  if (!row)
    return [];
  // Resolve next-token classifications backwards. A change to the first
  // token of a later line need not invalidate or re-lex any preceding line.
  let next = "";
  let binding = bindingContinues(analysis, index, row.state.bindingPath);
  const spans = [];
  for (let i = row.tokens.length - 1; i >= 0; --i) {
    const token = row.tokens[i];
    if ((token.colonKind || token.typeName) && !next) {
      for (let tail = index + 1; tail < analysis.rows.length && !next; ++tail)
        next = analysis.rows[tail].tokens.find(following => following.tag)?.tag ?? "";
    }
    let kind = token.kind;
    if (token.qmlBinding === "name" && binding)
      kind = "property";
    else if (token.colonKind && next === ":")
      kind = token.colonKind;
    else if (token.typeName && next === "{")
      kind = "type";
    else if (kind === "plain" && token.identifier && ids?.has(token.identifier))
      kind = "id";
    spans.push({start: token.start, end: token.end, kind});
    if (token.tag) {
      next = token.tag;
      binding = token.qmlBinding === "colon" || binding && !!token.qmlBinding;
    }
  }
  return spans.reverse();
}

function linearize(channel) {
  return channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4;
}

function luminance(ink) {
  return 0.2126 * linearize(ink.r) + 0.7152 * linearize(ink.g) + 0.0722 * linearize(ink.b);
}

function contrast(ink, surface) {
  const a = luminance(ink);
  const b = luminance(surface);
  return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
}

function oklab(ink) {
  const [r, g, b] = [ink.r, ink.g, ink.b].map(linearize);
  const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return [0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s];
}

function oklabToLinear(lightness, a, b) {
  const l = (lightness + 0.3963377774 * a + 0.2158037573 * b) ** 3;
  const m = (lightness - 0.1055613458 * a - 0.0638541728 * b) ** 3;
  const s = (lightness - 0.0894841775 * a - 1.2914855480 * b) ** 3;
  return [4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s];
}

function inGamut(channels) {
  return channels.every(channel => channel >= -1e-7 && channel <= 1 + 1e-7);
}

function srgb(channel) {
  const linear = Math.min(1, Math.max(0, channel));
  const gamma = linear <= 0.0031308 ? 12.92 * linear : 1.055 * linear ** (1 / 2.4) - 0.055;
  return Math.round(gamma * 255) / 255;
}

function withLightness(lightness, a, b) {
  let channels = oklabToLinear(lightness, a, b);
  if (!inGamut(channels)) {
    let low = 0;
    let high = 1;
    for (let step = 0; step < 30; ++step) {
      const mid = (low + high) / 2;
      if (inGamut(oklabToLinear(lightness, a * mid, b * mid)))
        low = mid;
      else
        high = mid;
    }
    channels = oklabToLinear(lightness, a * low, b * low);
  }
  return Qt.rgba(...channels.map(srgb), 1);
}

function readableInk(ink, plain, surface) {
  if (contrast(ink, surface) >= 4.5)
    return ink;
  const [start, a, b] = oklab(ink);
  const end = oklab(plain)[0];
  for (let step = 1; step <= 32; ++step) {
    const adjusted = withLightness(start + (end - start) * step / 32, a, b);
    if (contrast(adjusted, surface) >= 4.5)
      return adjusted;
  }
  return plain;
}

function distinctInk(inks, placed) {
  let farthest = inks[0];
  let distance = -1;
  for (const ink of inks) {
    const [l, a, b] = oklab(ink);
    const nearest = Math.min(...placed.map(([p, q, r]) => Math.hypot(l - p, a - q, b - r)));
    if (nearest >= 0.08)
      return ink;
    if (nearest > distance) {
      distance = nearest;
      farthest = ink;
    }
  }
  return farthest;
}

function palette(theme, scheme) {
  const plain = theme.mOnSurface;
  const surface = theme.mSurface;
  const inks = {mOnSurface: plain};
  const colours = {};
  const placed = [];
  for (const {kinds, roles} of schemeStyle(scheme).groups) {
    const options = roles.map(role => inks[role] ?? (inks[role] = readableInk(theme[role], plain, surface)));
    const ink = options.length === 1 ? options[0] : distinctInk(options, placed);
    if (!kinds.includes("comment"))
      placed.push(oklab(ink));
    for (const kind of kinds)
      colours[kind] = ink;
  }
  return colours;
}
