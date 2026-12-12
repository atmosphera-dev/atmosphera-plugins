.pragma library
.import QtQuick as Quick
.import "SourceMarkers.js" as Markers
.import "ValueLiterals.js" as Values

// Source metadata contains no live application objects. Each declaration key
// matches the editor marker and the analyzer receipt for the same bytes.
const word = /^[A-Za-z_$][\w$]*$/;

function parameters(tokens, structure, start) {
  const end = structure.close.get(start);
  if (tokens[start]?.value !== "(" || end === undefined)
    return null;
  const result = [];
  for (let i = start + 1; i < end; ++i) {
    if (structure.parent[i] !== start || (i !== start + 1 && tokens[i - 1].value !== ","))
      continue;
    const token = tokens[i].value;
    if (word.test(token))
      result.push(token);
    else
      return null; // We have no parameter name for a destructured argument.
  }
  return result;
}

function relativePath(file, target) {
  if (target.startsWith("/") || target.includes("\\") || target.includes(":"))
    return "";
  const segments = file.split("/");
  segments.pop();
  for (const step of target.split("/")) {
    if (step === "." || !step)
      continue;
    if (step === "..") {
      if (!segments.length)
        return "";
      segments.pop();
    } else {
      segments.push(step);
    }
  }
  return segments.join("/");
}

function describe(file, text) {
  const interpolations = [];
  const tokens = Markers.sourceTokens(text, interpolations);
  const structure = Markers.tokenStructure(tokens);
  const script = /\.m?js$/.test(file);
  const declarations = script || !Markers.canMark(tokens, interpolations) ? [] : Markers.objectDeclarations(text, tokens);
  const objects = [];
  const blocks = new Map();
  const imports = new Map();
  const modules = new Map();
  const methods = [];
  let nextDeclaration = 0;
  for (let i = 0; i < tokens.length; ++i) {
    const token = tokens[i];
    const parent = structure.parent[i];
    const value = token.value;
    const at = offset => tokens[i + offset]?.value ?? "";
    const declaration = declarations[nextDeclaration];
    if (declaration && declaration.offset === token.end && value === "{") {
      const row = Object.assign({}, declaration, {file, end: tokens[structure.close.get(i)]?.end ?? text.length,
        key: Markers.declarationKey(file, declaration.typeLine, declaration.typeColumn),
        id: "", inlineName: "", properties: [], methods: [], signals: [], parent: blocks.get(parent)?.key ?? ""});
      let typeStart = i - 1;
      while (tokens[typeStart - 1]?.value === ".")
        typeStart -= 2;
      if (tokens[typeStart - 3]?.value === "component")
        row.inlineName = tokens[typeStart - 2].value;
      row.qualifiedType = tokens.slice(typeStart, i).map(entry => entry.value).join("");
      if (!row.inlineName && tokens[i - 1]?.value === row.type) {
        const preceding = tokens[typeStart - 1]?.value;
        row.placement = preceding !== ":" ? "child" :
          tokens[typeStart - 2]?.value === "delegate" && tokens[typeStart - 3]?.value !== "." ? "delegate" : "binding";
      }
      blocks.set(i, row);
      objects.push(row);
      ++nextDeclaration;
      continue;
    }
    if (parent === undefined && value === "import" && /^['"]/.test(at(1)) && at(2) === "as" && word.test(at(3))) {
      const path = relativePath(file, at(1).slice(1, -1));
      if (/\.m?js$/.test(path))
        imports.set(at(3), {file: path, line: token.line});
    }
    if (parent === undefined && value === "import" && word.test(at(1))) {
      let end = i + 2;
      while (tokens[end]?.value === "." && word.test(tokens[end + 1]?.value ?? ""))
        end += 2;
      const module = tokens.slice(i + 1, end).map(row => row.value).join("");
      if (/^\d/.test(tokens[end]?.value ?? ""))
        ++end;
      const qualifier = tokens[end]?.value === "as" ? tokens[end + 1]?.value : "";
      modules.set(qualifier, (modules.get(qualifier) ?? []).concat(module));
    }
    const owner = blocks.get(parent);
    if (value === "function" && word.test(at(1)) && (owner || script && parent === undefined) &&
        !["=", ":", "return"].includes(at(-1))) {
      const params = parameters(tokens, structure, i + 2);
      if (params)
        (owner?.methods ?? methods).push({name: at(1), params, effectKey: `${owner?.key ?? file}.${at(1)}`});
    }
    if (!owner)
      continue;
    if (value === "id" && at(1) === ":" && word.test(at(2)))
      owner.id = at(2);
    if (value === "id" && at(1) === ":")
      owner.idLine = token.line;
    if (value === "signal" && word.test(at(1)))
      owner.signals.push(at(1));
    if (value === "property") {
      let name = i + 2;
      while (tokens[name]?.value === "." && word.test(tokens[name + 1]?.value ?? ""))
        name += 2;
      if (tokens[name]?.value === "<") {
        while (name < tokens.length && tokens[name].value !== ">" && tokens[name].line === token.line)
          ++name;
        ++name;
      }
      if (word.test(tokens[name]?.value ?? "")) {
        const type = tokens.slice(i + 1, name).map(row => row.value).join("");
        const binding = tokens[name + 1]?.value === ":" ? tokens[name + 2] : null;
        // Keep a simple source chain for declared type provenance, not evaluation.
        const chain = [];
        if (binding && word.test(binding.value)) {
          chain.push(binding.value);
          for (let j = name + 3; tokens[j]?.value === "." && word.test(tokens[j + 1]?.value ?? ""); j += 2)
            chain.push(tokens[j + 1].value);
        }
        owner.properties.push({name: tokens[name].value, type, line: token.line, chain});
      }
    }
  }
  return {file, objects, imports, modules, methods};
}

function declarationForPart(source, part) {
  let match = null;
  for (const object of source.objects)
    if (object.markable && part.start >= object.offset && part.end <= object.end)
      match = object;
  return match;
}

function sourcesFor(texts) {
  const files = new Map();
  const objects = new Map();
  for (const [file, text] of Object.entries(texts ?? {})) {
    const source = describe(file, text);
    files.set(file, source);
    for (const row of source.objects)
      objects.set(row.key, row);
  }
  return {files, objects};
}

function shellTypes(texts) {
  const index = sourcesFor(texts);
  const types = new Map();
  for (const source of index.files.values()) {
    for (const row of source.objects) {
      const name = row.inlineName || (!row.parent ? row.file.split("/").pop().slice(0, -4) : "");
      if (name)
        types.set(name, types.has(name) ? null : row);
    }
  }
  return types;
}

function indexedShellText(types, texts, file) {
  if (![...types.values()].some(row => row?.file === file))
    return undefined;
  return texts[file];
}

function typeOrigin(object, index, data) {
  if (!object)
    return {};
  const qualified = object.qualifiedType.split(".");
  const name = object.type;
  const qualifier = qualified.pop() === name ? qualified.join(".") : "";
  const source = index.files.get(object.file);
  const local = source?.objects.find(row => row.inlineName === name) ??
    index.files.get(relativePath(object.file, name + ".qml"))?.objects[0];
  if (!qualifier && local && local !== object)
    return {declaredType: name, origin: "plugin", typeFile: local.file, typeLine: local.line};
  const modules = source?.modules.get(qualifier) ?? [];
  const native = data.nativeTypes?.[name];
  if (native && modules.includes(native.module))
    return {declaredType: name, nativeType: name, origin: native.origin, typeFile: "", nativeProperties: native.properties, lazy: native.lazy};
  return {declaredType: name};
}

function objectFacts(object, origin, receipt, extra = {}) {
  const propertyFacts = Object.create(null);
  for (const row of object.properties)
    propertyFacts[row.name] = Object.assign({}, row, {passive: row.type !== "alias" && !extra.denied?.includes(row.name)});
  const methods = object.methods.map(row => Object.assign({}, row, {
    effect: receipt?.functionEffects?.[row.effectKey], receiverProven: extra.receiverProven === true
  }));
  return Object.assign({native: true, object, properties: object.properties.map(row => row.name), propertyFacts,
    methods, signals: object.signals, reflectionSafe: receipt?.reflectionSafe === true}, origin, extra);
}

// A marker is considered only on a completed QML object. The analyzer
// reserves these names in admitted sources; no caller-provided location
// string can select the read proof.
function markedObject(value, index, receipt) {
  if (!Values.nativeBrand(value) || !Object.getOwnPropertyNames(value).includes("__pgDeclaration"))
    return null;
  const read = Values.passiveRead(value, "__pgDeclaration", {native: true, propertyFacts: {__pgDeclaration: {passive: true}}});
  const row = index.objects.get(read.value);
  return row?.markable && receipt.sources?.includes(row.file) ? row : null;
}

function resolveId(value, source, name, index, receipt) {
  if (!source.objects.some(row => row.id === name))
    return {state: "missing"};
  const read = Values.passiveRead(value, "__pgId", {native: true, propertyFacts: {__pgId: {passive: true}}});
  if (typeof read.value !== "function")
    return {state: "missing"};
  try {
    const target = read.value.call(value, name);
    const row = markedObject(target, index, receipt);
    return row?.id === name && row.file === source.file ? {state: "value", value: target, row} : {state: "missing"};
  } catch (_) {
    return {state: "missing"};
  }
}

function valueFacts(owner, facts, name, value, environment) {
  const property = facts.propertyFacts?.[name];
  const declaration = property && {file: facts.object.file, line: property.line};
  const index = environment.index;
  const receipt = environment.receipt;
  const row = markedObject(value, index, receipt);
  if (row)
    return objectFacts(row, typeOrigin(row, index, environment), receipt, {receiverProven: true});
  const shellType = environment.shellType?.(value, facts, name);
  const shell = shellType && environment.shellTypes?.get(shellType);
  if (shell)
    return objectFacts(shell, {declaredType: shellType, origin: "shell", typeFile: shell.file, typeLine: shell.line},
      {reflectionSafe: false}, {declaration, denied: shellType === "Values" ? ["colorKeyModel"] : []});
  const native = {"Rectangle.color": "color", "Text.color": "color", "Text.font": "font", "SystemClock.date": "date"};
  const type = property?.type || native[facts.nativeType + "." + name];
  return {declaredType: type === "var" ? undefined : type, ownerType: facts.declaredType, propertyName: name, declaration,
    native: Values.VALUE_TYPES.includes(type) || ["date", "url"].includes(type), reflectionSafe: facts.reflectionSafe === true,
    detachedVariant: facts.receiverProven === true && property?.type === "var" && property.passive === true};
}

function nativeTypes(inventory) {
  const result = Object.create(null);
  for (const key of Object.keys(inventory)) {
    const [format, name] = key.split("-");
    const module = format === "quickshell" && name === "SystemClock" ? "Quickshell"
      : format === "qt" && ["Item", "Text", "Rectangle", "Repeater"].includes(name) ? "QtQuick" : "";
    if (module)
      result[name] = Object.assign({origin: format === "qt" ? "qt:" + module : format, module}, inventory[key]);
  }
  return result;
}

function staticPart(source, object, sourceText, part, environment) {
  if (part.kind === "call" || part.resultCall)
    return null;
  if (part.lexicalUnproven)
    return {state: "unchecked"};
  const chain = part.chain;
  const prefix = chain[0];
  const facts = object ? objectFacts(object, typeOrigin(object, environment.index, environment), null) : {};
  if (chain.length > 1 && ["Layout", "Accessible", "Keys"].includes(prefix))
    return {state: "attached", label: chain.join(".")};
  const bound = part.binding?.name;
  const type = facts.propertyFacts?.[bound]?.type ||
    ({"Rectangle.color": "color", "Text.color": "color"})[facts.nativeType + "." + bound];
  const candidate = sourceValue(sourceText, part, {declaredType: type, native: type === "color"});
  if (candidate)
    return candidate;
  const script = chain.length === 1 && part.kind === "chain" && source.imports.get(prefix);
  if (script) {
    const methods = environment.index.files.get(script.file)?.methods ?? [];
    return {state: "value", part: {importedFile: script.file, methods, declaration: {file: source.file, line: script.line}}};
  }
  return null;
}

function enclosingItems(object, source, lookup) {
  if (!object)
    return [];
  const own = lookup(object).filter(({row}) => row.key === object.key);
  // A missing visual instance doesn't get substituted by its parent. Only
  // reviewed non-visual declarations can be found through their generated id.
  if (own.length || !object.id || !["SystemClock", "QtObject"].includes(object.type))
    return own;
  const parent = source.objects.find(row => row.key === object.parent);
  return parent ? enclosingItems(parent, source, lookup) : [];
}

function repeaterSeats(object, source, lookup, environment, recordedCall = false) {
  const origin = typeOrigin(object, environment.index, environment);
  if (origin.nativeType !== "Repeater")
    return [];
  // As a scene node the Repeater is empty. For the recorder we need only
  // the proven owner itself: the visible-tree walk and exact declaration key
  // identify it without asking which items it produced or reading its model.
  const own = lookup(object, true).filter(match => match.row === object);
  if (own.length !== 1 || !(own[0].value instanceof Quick.Repeater))
    return [];
  if (recordedCall)
    return own;
  const children = source.objects.filter(row => row.parent === object.key && ["delegate", "child"].includes(row.placement));
  const delegate = children.length === 1 ? children[0] : null;
  // The inherited scene walk already knows which marked items are visible.
  // Its line query can include same-line siblings; the declaration key cannot.
  if (!delegate?.markable || delegate.idLine || !lookup(delegate).some(match => match.row === delegate))
    return [];
  return own;
}

function decodeStringToken(token) {
  const escapes = {b: "\b", f: "\f", n: "\n", r: "\r", t: "\t", v: "\v", 0: "\0"};
  const body = token.slice(1, -1);
  let bad = false;
  const value = body.replace(/\\(?:\r\n|x[\da-fA-F]{2}|u[\da-fA-F]{4}|u\{[\da-fA-F]+\}|[^])/g, (escape, offset) => {
    const code = escape.slice(1);
    if (/^[\r\n\u2028\u2029]/.test(code))
      return "";
    if (code.length > 1 && code[0] === "u" && code[1] === "{") {
      const point = parseInt(code.slice(2, -1), 16);
      if (point <= 0x10ffff)
        return String.fromCodePoint(point);
    } else if (code.length > 1) {
      return String.fromCharCode(parseInt(code.slice(1), 16));
    } else if (!/^[xu0-9]$/.test(code) || code === "0" && !/\d/.test(body[offset + 2] ?? "")) {
      return escapes[code] ?? code;
    }
    bad = true;
    return "";
  });
  return bad ? null : value;
}

function sourceValue(text, part, facts) {
  if (part.kind === "literal") {
    const tokens = part.literalTokens ?? [text.slice(part.start, part.end)];
    const token = tokens[tokens.length - 1];
    let value;
    if (token === "true" || token === "false")
      value = token === "true";
    else if (/^["']/.test(token)) {
      value = decodeStringToken(token);
      if (value === null)
        return {state: "unchecked"};
      if (facts.declaredType === "color")
        return {state: "value", value: Qt.color(value), part: facts};
    } else {
      value = (tokens.length === 2 && tokens[0] === "-" ? -1 : 1) * Number(token);
    }
    return {state: "value", value, part: facts};
  }
  if (part.kind === "chain" && part.chain.length === 2) {
    const enumLiteral = part.chain.join(".");
    const note = Values.enumNameFor({enumLiteral});
    const match = note && Values.ENUMS[note].find(row => row[0] === enumLiteral);
    if (match)
      return {state: "value", value: match[1], part: {enumLiteral}};
  }
  return null;
}

function readCall(item, object, key, environment) {
  const {index, receipt} = environment;
  if (markedObject(item, index, receipt) !== object)
    return {state: "unchecked"};
  // The current source and declaration marker prove this readonly var was
  // allocated by the recorder as an object literal. Only its own data slots
  // may be read; plugin/shell results get the normal reflection gate below.
  const store = Values.passiveRead(item, "__pgCalls", {native: true, propertyFacts: {__pgCalls: {passive: true}}});
  if (store.state !== "value" || !store.value || typeof store.value !== "object")
    return {state: "unchecked"};
  if (Values.ownDataProperty(store.value, "!" + key)?.value !== true)
    return {state: "notRun"};
  const slot = Values.ownDataProperty(store.value, key);
  if (!slot)
    return {state: "unchecked"};
  const value = slot.value;
  const row = markedObject(value, index, receipt);
  const facts = row ? objectFacts(row, typeOrigin(row, index, environment), receipt, {receiverProven: true})
    : {reflectionSafe: receipt?.reflectionSafe === true && !Values.nativeBrand(value)};
  return {state: "value", value, part: facts};
}

function partOnItem(item, object, source, part, environment, callKey) {
  const {index, receipt} = environment;
  const native = typeOrigin(object, index, environment);
  const initial = objectFacts(object, native, receipt, {receiverProven: true});
  const step = (owner, facts, name, value) => valueFacts(owner, facts, name, value, environment);
  if (callKey)
    return readCall(item, object, callKey, environment);
  if (part.kind === "binding")
    return Values.readChain(item, part.chain, step, initial);
  if (part.kind !== "chain" && part.kind !== "id")
    return null;
  if (part.lexicalUnproven)
    return {state: "unchecked"};
  const first = part.chain[0];
  const id = resolveId(item, source, first, index, receipt);
  if (id.state === "value") {
    const facts = objectFacts(id.row, typeOrigin(id.row, index, environment), receipt, {receiverProven: true,
      declaration: {file: id.row.file, line: part.kind === "id" ? id.row.idLine : id.row.line, here: part.kind === "id"}});
    return Values.readChain(id.value, part.chain.slice(1), step, facts);
  }
  const local = Values.readChain(item, part.chain, step, initial);
  if (local.state !== "missing" || !source.objects[0]?.id || source.objects[0] === object)
    return local;
  const fileRoot = resolveId(item, source, source.objects[0].id, index, receipt);
  if (fileRoot.state !== "value")
    return local;
  return Values.readChain(fileRoot.value, part.chain, step,
    objectFacts(fileRoot.row, typeOrigin(fileRoot.row, index, environment), receipt, {receiverProven: true}));
}

function resolvePart(staged, file, text, part, frames, data, shellType) {
  const index = staged?.inspection ?? sourcesFor({[file]: text});
  const source = index.files.get(file) ?? describe(file, text);
  const object = declarationForPart(source, part);
  const environment = Object.assign({index, shellType}, data);
  const staticValue = staticPart(source, object, text, part, environment);
  const relevant = frames.filter(frame => frame.file === file || staged?.admissions[frame.role]?.sources?.includes(file));
  const declaredType = staticValue?.part?.declaredType || object?.properties.find(row => row.name === part.binding?.name)?.type;
  if (relevant.some(frame => ["failed", "refused", "cancelled"].includes(frame.attempt.status)))
    return {state: "error", part: {declaredType}};
  if (!staged || relevant.some(frame => !settledFrame(staged, frame.role, frame.hostId, frame.attempt)))
    return {state: "catchingUp", part: {declaredType}};
  if (staticValue)
    return staticValue;
  if (!relevant.length)
    return {state: "notShown", part: {declaredType}};
  if (staged.sources[file] !== text)
    return {state: "catchingUp", part: {declaredType}};
  if (!object)
    return null;
  const call = part.kind === "call" ? part : part.resultCall;
  const callKey = call && Markers.callResultKey(text, file, call);
  const reads = [];
  let hasItems = false;
  for (const frame of relevant) {
    const receipt = staged.admissions[frame.role];
    environment.receipt = receipt;
    const lookup = (row, includeEmpty) => frame.itemsFor(file + ":" + row.line, includeEmpty === true)
      .map(value => ({value, row: markedObject(value, index, receipt)})).filter(match => match.row);
    const seats = object.type === "Repeater" ? repeaterSeats(object, source, lookup, environment, !!callKey) : enclosingItems(object, source, lookup);
    for (const seat of seats) {
      let current = seat;
      if (seat.row !== object) {
        const id = resolveId(seat.value, source, object.id, index, receipt);
        if (id.row !== object)
          continue;
        current = id;
      }
      hasItems = true;
      const read = partOnItem(current.value, object, source, part, environment, callKey);
      if (read?.state === "value") {
        const provenance = Object.assign({}, environment);
        read.memberFacts = (owner, facts, name, value) => valueFacts(owner, facts, name, value, provenance);
      }
      reads.push(read);
    }
  }
  return (callKey ? collapseCallReads(reads) : collapseReads(reads)) ??
    (hasItems ? null : {state: object.type === "Repeater" ? "unchecked" : "offscreen", part: {declaredType}});
}

function collapseCallReads(reads) {
  const recorded = reads.filter(row => row.state === "value");
  if (!recorded.length)
    return reads.find(row => row.state === "unchecked") ?? reads[0] ?? null;
  const repeated = Values.repeatedValue(recorded.map(row => row.value));
  return Object.assign({}, recorded[0], {varies: repeated.varies || reads.some(row => row.state === "notRun"), recordedCall: true});
}

function collapseReads(reads) {
  const first = reads.find(row => row && row.state !== "missing");
  if (!first)
    return null;
  if (first.state !== "value")
    return first;
  const repeated = Values.repeatedValue(reads.filter(row => row?.state === "value").map(row => row.value));
  return Object.assign({}, first, {varies: repeated.varies});
}

function settledFrame(staged, role, hostId, attempt) {
  if (!staged || !attempt || staged.admissions[role]?.admitted !== true)
    return false;
  return attempt.status === "loaded" && attempt.generation === staged.generation &&
    attempt.requestId === staged.generation + ":" + hostId && attempt.serving === staged.root.split("/").pop();
}
