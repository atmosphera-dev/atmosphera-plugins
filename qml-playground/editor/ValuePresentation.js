.pragma library
.import "ValueLiterals.js" as Values

const statusNotes = Object.freeze({
    error: "Your edit has an error, so the preview still shows the old version. Values show again once it is fixed.",
    catchingUp: "The preview is catching up with your last change.",
    offscreen: "This part isn't on screen right now, so there's no value to read.",
    notRun: "Hasn't run yet.",
    notShown: "This file isn't shown in the preview, so there's no value to read.",
    removed: "This part is no longer in the code.",
    unchecked: "not checked"
});
const methodNotes = Object.freeze({error: "gave an error", needsArgs: "needs arguments", sideEffects: "has side effects", unchecked: "not checked"});
const wholeTypes = Object.freeze({Date: "date", Array: "list"});
const repeatedNote = "Varies across repeated items; this is the first one in the preview.";
const repeatedCallNote = "Varies across repeated items; this is the first recorded result in the preview.";

function heading(rows, name, depth, note = "", count = "") {
    rows.push({kind: "heading", name, depth, note, count});
}

function appendSection(rows, entries, name, depth, count, context, note = "") {
    const filtered = context.panel && context.filter ? filterRows(entries, context.filter) : entries;
    const matching = filtered.filter(row => row.depth === depth).length;
    if (depth === 0) {
        heading(rows, name, depth, note, context.panel ? (context.filter ? matching + " of " + count : String(count)) : "");
        if (!count || !matching)
            rows.push({kind: "empty", text: context.filter ? "No names match" : "none", depth});
    }
    for (const row of filtered)
        rows.push(row);
}

function filterRows(rows, text) {
    const tree = [];
    const path = [tree];
    for (const row of rows) {
        const depth = row.depth ?? 0;
        path.length = depth + 1;
        const children = [];
        path[depth].push(Object.assign({}, row, {children}));
        path.push(children);
    }
    const flat = [];
    function flatten(nodes) {
        for (const row of nodes) {
            flat.push(row);
            flatten(row.children);
        }
    }
    flatten(Values.filterMembers(tree, text).rows);
    return flat;
}

function locationRow(rows, label, file, line, readOnly, here = false) {
    rows.push({kind: "where", name: label, text: file + (line ? ", line " + line : ""),
        link: line || !file.endsWith("(no file to open)") ? (here ? null : {file, line, readOnly}) : null});
}

function locations(rows, facts) {
    if (facts.declaration) {
        const {file, line, here} = facts.declaration;
        locationRow(rows, facts.importedFile ? "Imported in" : "Declared in", file, line, false, here);
    }
    if (facts.importedFile)
        locationRow(rows, "File", facts.importedFile, 0, false);
    else if (facts.typeFile)
        locationRow(rows, "Type from", facts.typeFile, facts.typeLine, facts.origin === "shell");
    else if (facts.object) {
        const source = facts.origin === "quickshell" ? "Quickshell" : facts.origin?.startsWith("qt:") ? "Qt Quick" : facts.declaredType;
        locationRow(rows, "Type from", source + " (no file to open)", 0, false);
    }
}

function swatch(type, text) {
    return type === "color" && text !== null ? text.slice(1, -1) : "";
}

function plainRows(value, type, facts, text) {
    const choices = Values.enumValuesFor(value, facts);
    const options = choices.length ? choices : type === "boolean" ? [{text, current: true}, {text: value ? "false" : "true"}]
        : [{text: Values.displayLiteral(value, text), copy: text}];
    return options.map(choice => ({kind: "value", key: "value:" + choice.text, text: choice.text,
        copy: choice.copy ?? choice.text, swatch: swatch(type, choice.text), aside: choice.current ? "current" : "",
        alternate: (choices.length > 1 || type === "boolean") && !choice.current}));
}

function appendPath(path, name, indexed = false) {
    if (path === null)
        return null;
    if (indexed)
        return path + name;
    return /^[A-Za-z_$][\w$]*$/.test(name) ? path + "." + name : path + "[" + Values.quoteText(name) + "]";
}

function memberRowKey(parent, kind, name) {
    return parent + ":" + kind + ":" + JSON.stringify(name);
}

function insertPartOf(rows, target, options) {
    const {ownerRead, ownerTarget, panel} = options;
    if (panel || !ownerTarget || ownerRead?.state !== "value" || ownerRead.part?.importedFile)
        return;
    const member = target.part?.chain[target.part.chain.length - 1];
    const type = Values.typeNameOf(ownerRead.value, ownerRead.part).name;
    const {properties} = Values.membersOf(ownerRead.value, type, Object.assign({}, ownerRead.part, {panel: true}));
    if (!properties.some(row => row.name === member))
        return;
    let at = rows.length;
    while (at > 0 && rows[at - 1].kind !== "where")
        --at;
    rows.splice(at, 0, {kind: "where", name: "Part of", text: ownerTarget.path, type, count: properties.length,
        aside: "Show all " + properties.length, detailsTarget: ownerTarget, memberKey: memberRowKey(ownerTarget.path, "p", member)});
}

function memberFacts(context, owner, facts, member) {
    // Only the inspector can add source/native proof. Unresolved values and
    // method results start opaque, unless they already have a safe JS origin.
    const jsonChild = {ownerType: facts.declaredType, propertyName: member.key ?? member.name,
        reflectionSafe: facts.reflectionSafe === true && !facts.native};
    return context.memberFacts && facts.native ? context.memberFacts(owner, facts, member.key ?? member.name, member.value) : jsonChild;
}

function displayValue(value, facts, locale) {
    const type = Values.typeNameOf(value, facts).name;
    const literal = Values.literalFor(value, facts);
    if (literal !== null)
        return {type, text: Values.displayLiteral(value, literal), swatch: swatch(type, literal), literal,
            syntax: Values.enumNameFor(facts) ? "enum" : type};
    const tag = Values.valueTag(value, facts);
    const words = type === "Date" && Values.dateWords(value, locale, facts);
    // A checked JS array's length is an own data property. Qt list wrappers
    // and opaque objects do not enter this branch.
    const length = tag === "[object Array]" && Values.ownDataProperty(value, "length")?.value;
    return {type, text: words ? words.short : typeof length === "number" ? length + " items" : tag ? "{...}" : "not checked",
        literal, foldable: !!tag};
}

function appendMore(rows, count, seen, group, depth, ownerKey) {
    if (seen < count)
        rows.push({kind: "more", key: ownerKey + ":more:" + group, depth,
            text: "Show all " + count + (group === "items" ? " items" : ""), group, count});
}

function appendMember(rows, member, owner, facts, context, depth, path, key, ancestors) {
    if (member.state === "unchecked") {
        rows.push({kind: "member", name: member.name, key, depth, text: "not checked"});
        return;
    }
    const next = memberFacts(context, owner, facts, member);
    const view = displayValue(member.value, next, context.locale);
    const cycle = view.foldable && ancestors.includes(member.value);
    const open = view.foldable && !cycle && context.folds.includes(key);
    const number = view.syntax === "enum" ? Values.numberLiteral(member.value) : "";
    rows.push(Object.assign({}, view, {kind: "member", name: member.name, key, depth,
        copy: view.literal, fold: view.foldable && !cycle, open,
        text: cycle ? "(same as above)" : view.text, aside: member.aside || number}));
    if (open)
        appendObject(rows, member.value, view.type, next, context, depth + 1, path, key, ancestors.concat([member.value]));
}

function appendMethod(rows, method, value, type, facts, context, depth, path, key, ancestors) {
    const copy = path === null ? null : Values.callLiteral(path, method.name, method.params);
    const matches = !context.filter || method.name.toLowerCase().includes(context.filter.toLowerCase());
    const result = matches && method.state === "run" && context.visibleMethods.includes(key)
        ? Values.safeResults(value, type, [method], [method.name], facts)[method.name] : null;
    const state = result?.state ?? method.state;
    const resultFacts = {}; // A method's effect does not prove the origin of its return value.
    const view = state === "result" ? displayValue(result.value, resultFacts, context.locale) : null;
    const cycle = view?.foldable && ancestors.includes(result.value);
    const open = view?.foldable && !cycle && context.folds.includes(key);
    rows.push({kind: "method", key, name: method.name, params: "(" + method.params.join(", ") + ")", depth, copy,
        type: "method", resultType: view?.foldable ? view.type : "", syntax: view?.syntax ?? "",
        text: cycle ? "(same as above)" : view?.text ?? methodNotes[state] ?? "", arrow: state === "result" || state === "error",
        runnable: method.state === "run", fold: !!view?.foldable && !cycle, open: !!open});
    if (open)
        appendObject(rows, result.value, view.type, resultFacts, context, depth + 1, copy, key, ancestors.concat([result.value]));
}

function appendObject(rows, value, type, facts, context, depth, path, key, ancestors, date = null, hint = null) {
    const data = Values.membersOf(value, type, Object.assign({}, facts, {panel: context.panel}));
    if (data.state === "unchecked") {
        rows.push({kind: "note", text: statusNotes.unchecked, icon: "info-circle", depth});
        return;
    }
    if (data.stored !== undefined) {
        const text = Values.numberLiteral(data.stored);
        const destination = depth === 0 && context.panel ? context.preamble : rows;
        destination.push({kind: "stored", key: key + ":stored", name: "Stored inside", type: "number", syntax: "number",
            text, copy: text, depth, note: hint?.stored ?? ""});
    }
    const top = depth === 0;
    const array = type === "Array";
    const properties = data.properties;
    const methods = top ? data.methods : type === "Date" ? data.methods.filter(row => row.state === "run") : [];
    const propertyLimit = context.panel ? properties.length : top ? (array ? 9 : 8) : 3;
    const methodLimit = context.panel ? methods.length : top && properties.length === 0 ? 8 : 3;
    if (top && context.panel && (context.filter || properties.length + methods.length > 20))
        rows.push({kind: "filter"});
    const propertyRows = [];
    for (const member of properties.slice(0, propertyLimit)) {
        const target = appendPath(path, member.name, array && member.key !== undefined);
        appendMember(propertyRows, member, value, facts, context, depth, target, memberRowKey(key, "p", member.name), ancestors);
    }
    appendSection(rows, propertyRows, "Properties", depth, properties.length, top ? context : {});
    appendMore(rows, properties.length - Number(array), propertyLimit - Number(array), array ? "items" : "properties", depth, key);
    const methodRows = [];
    for (const method of methods.slice(0, methodLimit))
        appendMethod(methodRows, method, value, type, facts, context, depth, path, memberRowKey(key, "m", method.name), ancestors);
    appendSection(rows, methodRows, "Methods", depth, methods.length, top ? context : {}, date && hint?.methodsNote ? hint.methodsNote.replace("{zone}", date.zone) : "");
    appendMore(rows, methods.length, methodLimit, "methods", depth, key);
}

function present(read, target, options = {}) {
    if (!read)
        return null;
    const facts = read.part ?? {};
    const rows = [];
    const path = target.path;
    const expression = target.expression === undefined ? path : target.expression;
    const model = {path, type: "", typeNote: "", summary: "", rows};
    if (read.state !== "value") {
        model.type = facts.declaredType === "var" ? "" : facts.declaredType ?? "";
        const text = read.state === "attached" ? "Values like " + read.label + " belong to the layout around this item and can't be read here." : statusNotes[read.state];
        if (text)
            rows.push({kind: "note", text, icon: read.state === "error" ? "alert-triangle" : "info-circle"});
        insertPartOf(rows, target, options);
        return model;
    }
    const value = read.value;
    const type = Values.typeNameOf(value, facts);
    model.type = type.name;
    model.typeNote = type.note;
    const literal = Values.literalFor(value, facts);
    const repeated = read.varies ? {kind: "note", text: read.recordedCall ? repeatedCallNote : repeatedNote, icon: "layout-grid"} : null;
    if (literal !== null && !facts.importedFile) {
        rows.push(...plainRows(value, type.name, facts, literal));
        if (repeated)
            rows.push(repeated);
    } else {
        const context = Object.assign({folds: [], visibleMethods: [], memberFacts: read.memberFacts}, options);
        const tag = Values.valueTag(value, facts);
        const origin = facts.origin ?? (Values.VALUE_TYPES.includes(type.name) ? "qt:QtQuick" : "js");
        const hint = facts.importedFile ? null : Values.typeHint(read.hints, origin, type.name);
        const date = type.name === "Date" ? Values.dateWords(value, context.locale, facts) : null;
        model.summary = date?.long ?? "";
        if (hint?.text)
            rows.push({kind: "hint", text: hint.text});
        if (date)
            rows.push({kind: "summary", text: model.summary});
        if (type.name === "font" && tag === "[object QMLValueTypeWrapper]") {
            const values = Values.membersOf(value, type.name, facts).properties;
            const field = name => values.find(row => row.name === name)?.value;
            rows.push({kind: "sample", text: "Aa Bb Cc 123", family: field("family"), weight: field("weight"),
                italic: field("italic"), pixelSize: field("pixelSize"), pointSize: field("pointSize")});
        }
        if (context.panel) {
            context.preamble = rows;
            const body = [];
            appendObject(body, value, type.name, facts, context, 0, expression, path, [value], date, hint);
            locations(rows, facts);
            if (repeated)
                rows.push(repeated);
            for (const row of body)
                rows.push(row);
        } else {
            locations(rows, facts);
            appendObject(rows, value, type.name, facts, context, 0, expression, path, [value], date, hint);
        }
        const whole = context.panel ? [] : Values.wholeLiteralFor(value, facts);
        if (whole.length) {
            heading(rows, "Copy the whole " + (wholeTypes[type.name] ?? type.name), 0);
            for (const option of whole)
                rows.push({kind: "value", key: "whole:" + option.label, text: option.text, copy: option.text, aside: option.label});
        }
        if (repeated && !context.panel)
            rows.push(repeated);
    }
    insertPartOf(rows, target, options);
    return model;
}
