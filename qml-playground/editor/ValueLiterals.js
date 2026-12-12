.pragma library
.import QtQuick as Quick
.import QtQml as Qml

// Source-proven names only. No inference from a numeric value, a member's
// spelling alone, or a value wrapper's shape.
const ENUMS = Object.freeze({
    "Text.HAlignment": [["Text.AlignLeft", 1], ["Text.AlignRight", 2], ["Text.AlignHCenter", 4], ["Text.AlignJustify", 8]],
    "Text.VAlignment": [["Text.AlignTop", 32], ["Text.AlignBottom", 64], ["Text.AlignVCenter", 128]],
    "Text.ElideMode": [["Text.ElideNone", 3], ["Text.ElideLeft", 0], ["Text.ElideMiddle", 1], ["Text.ElideRight", 2]],
    "Item.TransformOrigin": [["Item.TopLeft", 0], ["Item.Top", 1], ["Item.TopRight", 2], ["Item.Left", 3], ["Item.Center", 4], ["Item.Right", 5], ["Item.BottomLeft", 6], ["Item.Bottom", 7], ["Item.BottomRight", 8]],
    "Font.Weight": [["Font.Thin", 100], ["Font.ExtraLight", 200], ["Font.Light", 300], ["Font.Normal", 400], ["Font.Medium", 500], ["Font.DemiBold", 600], ["Font.Bold", 700], ["Font.ExtraBold", 800], ["Font.Black", 900]],
    "Font.Capitalization": [["Font.MixedCase", 0], ["Font.AllUppercase", 1], ["Font.AllLowercase", 2], ["Font.SmallCaps", 3], ["Font.Capitalize", 4]],
    "SystemClock.Precision": [["SystemClock.Hours", 1], ["SystemClock.Minutes", 2], ["SystemClock.Seconds", 3]],
    "Qt.Alignment": [["Qt.AlignLeft", 1], ["Qt.AlignRight", 2], ["Qt.AlignHCenter", 4], ["Qt.AlignJustify", 8], ["Qt.AlignAbsolute", 16], ["Qt.AlignTop", 32], ["Qt.AlignBottom", 64], ["Qt.AlignVCenter", 128], ["Qt.AlignBaseline", 256]]
});

const PROPERTY_ENUMS = Object.freeze({
    "Text.horizontalAlignment": "Text.HAlignment",
    "Text.verticalAlignment": "Text.VAlignment",
    "Text.elide": "Text.ElideMode",
    "Item.transformOrigin": "Item.TransformOrigin",
    "font.weight": "Font.Weight",
    "font.capitalization": "Font.Capitalization",
    "SystemClock.precision": "SystemClock.Precision",
    "Layout.alignment": "Qt.Alignment"
});

const VALUE_TYPES = Object.freeze(["color", "font", "size", "point", "rect", "vector2d", "vector3d", "vector4d", "quaternion", "matrix4x4", "Locale"]);
const QML_TYPES = Object.freeze([["TextInput", Quick.TextInput], ["TextEdit", Quick.TextEdit], ["Text", Quick.Text], ["Rectangle", Quick.Rectangle], ["Image", Quick.Image], ["Repeater", Quick.Repeater], ["Loader", Quick.Loader], ["ListView", Quick.ListView], ["GridView", Quick.GridView], ["Flickable", Quick.Flickable], ["Item", Quick.Item]]);
const COORDINATES = Object.freeze({
    size: ["width", "height"], point: ["x", "y"], rect: ["x", "y", "width", "height"],
    vector2d: ["x", "y"], vector3d: ["x", "y", "z"], vector4d: ["x", "y", "z", "w"],
    quaternion: ["scalar", "x", "y", "z"],
    matrix4x4: ["m11", "m12", "m13", "m14", "m21", "m22", "m23", "m24", "m31", "m32", "m33", "m34", "m41", "m42", "m43", "m44"]
});
const FONT_FIELDS = Object.freeze(["weight", "italic", "underline", "capitalization", "letterSpacing"]);
const MAX_COPY_DEPTH = 3;

const DATE_READERS = Object.freeze(["getFullYear", "getMonth", "getDate", "getDay", "getHours", "getMinutes", "getSeconds", "getMilliseconds", "getTime", "getTimezoneOffset", "toISOString", "toString", "toDateString", "toTimeString", "toUTCString", "valueOf"]);
const JS_METHODS = Object.freeze({
    Date: effectTable(DATE_READERS, [], [
        ["setDate", "day"], ["setFullYear", "year", "month", "day"], ["setHours", "hours", "minutes", "seconds", "ms"],
        ["setMilliseconds", "ms"], ["setMinutes", "minutes", "seconds", "ms"], ["setMonth", "month", "day"], ["setSeconds", "seconds", "ms"],
        ["setTime", "ms"], ["setUTCDate", "day"], ["setUTCFullYear", "year", "month", "day"], ["setUTCHours", "hours", "minutes", "seconds", "ms"],
        ["setUTCMilliseconds", "ms"], ["setUTCMinutes", "minutes", "seconds", "ms"], ["setUTCMonth", "month", "day"], ["setUTCSeconds", "seconds", "ms"], ["setYear", "year"]
    ]),
    Array: effectTable(["join", "toString"], [
        ["indexOf", "item"], ["includes", "item"], ["slice", "start", "end"], ["at", "index"],
        ["map", "callback"], ["filter", "callback"], ["find", "callback"], ["some", "callback"], ["every", "callback"],
        ["reduce", "callback", "initialValue"], ["concat", "items"]
    ], [["push", "item"], "pop", "shift", ["unshift", "item"], ["splice", "start", "deleteCount", "items"], ["sort", "compare"], "reverse", ["fill", "value", "start", "end"], ["copyWithin", "target", "start", "end"]]),
    String: effectTable(["toString", "valueOf", "toLowerCase", "toUpperCase", "trim"], [
        ["at", "index"], ["charAt", "index"], ["charCodeAt", "index"], ["indexOf", "text"], ["includes", "text"],
        ["endsWith", "text"], ["startsWith", "text"], ["slice", "start", "end"], ["substring", "start", "end"], ["split", "separator"]
    ], []),
    Number: effectTable(["toString", "valueOf"], [["toFixed", "digits"], ["toExponential", "digits"], ["toPrecision", "precision"]], []),
    Object: effectTable(["toString", "valueOf"], [["hasOwnProperty", "name"], ["isPrototypeOf", "value"], ["propertyIsEnumerable", "name"]], [])
});

const NATIVE_METHODS = Object.freeze({
    Item: effectTable([], [
        ["contains", "point"], ["mapToItem", "item", "x", "y"], ["childAt", "x", "y"],
        ["mapFromGlobal", "x", "y"], ["mapFromItem", "item", "x", "y"], ["mapToGlobal", "x", "y"], ["nextItemInFocusChain", "forward"]
    ], ["forceActiveFocus", "dumpItemTree", "ensurePolished", ["grabToImage", "callback", "targetSize"]]),
    Locale: effectTable([], [
        ["toString", "date", "format"], ["dateFormat", "type"], ["timeFormat", "type"], ["dateTimeFormat", "type"],
        ["currencySymbol", "format"], ["monthName", "month", "type"], ["standaloneMonthName", "month", "type"],
        ["dayName", "day", "type"], ["standaloneDayName", "day", "type"], ["toUpper", "text"], ["toLower", "text"]
    ], [])
});

const FAVOURITES = Object.freeze({
    Item: ["x", "y", "width", "height", "visible", "opacity"],
    Rectangle: ["x", "y", "width", "height", "visible", "opacity", "color", "radius", "border"],
    Text: ["x", "y", "width", "height", "visible", "opacity", "text", "color", "font"],
    SystemClock: ["date", "enabled", "precision", "hours", "minutes", "seconds"],
    PluginInstanceApi: ["pluginId", "theme", "manifest", "state", "stateLoaded", "settingsReady", "currentLanguage", "translationVersion"],
    font: ["family", "pointSize", "pixelSize", "weight", "italic", "underline"]
});
const ITEM_CARD_METHODS = Object.freeze(["contains", "forceActiveFocus", "mapToItem"]);

// Qt v6.12.0, src/quick/items/{qquickitem,qquickrectangle,qquicktext}.cpp;
// Quickshell v0.3.2, src/core/clock.{hpp,cpp}. Keys are exact proven native
// types, not a best-effort instanceof match or the label in the type pill.
// Only children explicitly listed here inherit a proof. Keep overrides ahead
// of base reads, including private/virtual dispatch through a base getter.
const PASSIVE_NATIVE = Object.freeze({
    Item: {reads: {
        x: "QQuickItem::x",
        y: "QQuickItem::y",
        z: "QQuickItem::z",
        width: "QQuickItem::width",
        height: "QQuickItem::height",
        opacity: "QQuickItem::opacity",
        visible: "QQuickItem::isVisible",
        enabled: "QQuickItem::isEnabled",
        rotation: "QQuickItem::rotation",
        scale: "QQuickItem::scale",
        clip: "QQuickItem::clip -> flags",
        focus: "QQuickItem::hasFocus",
        activeFocus: "QQuickItem::hasActiveFocus",
        state: "QQuickItem::state -> QQuickStateGroup::state (quick/util/qquickstategroup.cpp)",
        smooth: "QQuickItem::smooth",
        antialiasing: "QQuickItem::antialiasing",
        transformOrigin: "QQuickItem::transformOrigin",
        parent: "QQuickItem::parentItem",
        implicitWidth: "QQuickItem::implicitWidth -> QQuickItemPrivate::getImplicitWidth",
        implicitHeight: "QQuickItem::implicitHeight -> QQuickItemPrivate::getImplicitHeight",
        objectName: "QObject::objectName (qtbase src/corelib/kernel/qobject.cpp)"
    }},
    Rectangle: {base: "Item", reads: {
        color: "QQuickRectangle::color",
        radius: "QQuickRectangle::radius"
        // QQuickRectangle::border can allocate its QQuickPen on first read.
    }},
    Text: {base: "Item", overrides: ["implicitWidth", "implicitHeight"], reads: {
        text: "QQuickText::text",
        color: "QQuickText::color",
        font: "QQuickText::font",
        horizontalAlignment: "QQuickText::hAlign",
        verticalAlignment: "QQuickText::vAlign",
        elide: "QQuickText::elideMode",
        wrapMode: "QQuickText::wrapMode"
    }},
    SystemClock: {reads: {
        date: "SystemClock::date",
        enabled: "SystemClock::enabled",
        precision: "SystemClock::precision",
        hours: "SystemClock::hours",
        minutes: "SystemClock::minutes",
        seconds: "SystemClock::seconds"
    }}
});

function nativeReadAllowed(type, name) {
    for (let entry = ownDataProperty(PASSIVE_NATIVE, type)?.value; entry; entry = ownDataProperty(PASSIVE_NATIVE, entry.base)?.value) {
        if (ownDataProperty(entry.reads, name))
            return true;
        if (entry.overrides?.includes(name))
            return false;
    }
    return false;
}

// facts are created by the inspector from the serving source and exact
// receiver provenance. In particular, no binding on a native property is
// proof of a custom declaration, and a type label alone authorizes nothing.
function passiveRead(owner, name, facts) {
    if (facts?.native !== true || valueTag(owner, facts) !== "[object V4QObjectWrapper]")
        return {state: "unchecked"};
    const source = ownDataProperty(facts.propertyFacts ?? {}, name)?.value;
    const method = facts.methods?.find(row => row.name === name);
    const allowed = source ? source.passive === true
        : method ? method.receiverProven && methodState(method.effect, method.params.length) === "run"
        : nativeReadAllowed(facts.nativeType, name) && !facts.lazy?.includes(name);
    if (!allowed)
        return {state: "unchecked"};
    try {
        return {state: "value", value: owner[name]};
    } catch (_) {
        return {state: "unchecked"};
    }
}

function effectTable(noArgs, readers, changes) {
    const table = Object.create(null);
    for (const [effect, entries] of [["reads", noArgs.concat(readers)], ["changes", changes]]) {
        for (const entry of entries) {
            const [name, ...params] = typeof entry === "string" ? [entry] : entry;
            table[name] = Object.freeze({effect, params: Object.freeze(params)});
        }
    }
    return Object.freeze(table);
}

// `part` is inspector-owned source metadata, not a JS object from the draft.
function enumNameFor(part) {
    if (Object.prototype.hasOwnProperty.call(ENUMS, part.enumName))
        return part.enumName;
    if (part.enumLiteral) {
        for (const name of Object.keys(ENUMS)) {
            if (ENUMS[name].some(entry => entry[0] === part.enumLiteral))
                return name;
        }
    }
    const property = part.ownerType + "." + part.propertyName;
    return Object.prototype.hasOwnProperty.call(PROPERTY_ENUMS, property) ? PROPERTY_ENUMS[property] : "";
}

function enumValuesFor(value, part = {}) {
    const name = enumNameFor(part);
    if (typeof value !== "number" || !name)
        return [];
    if (name === "Qt.Alignment") {
        const bits = ENUMS[name].filter(entry => (value & entry[1]) !== 0);
        const known = bits.reduce((flags, entry) => flags | entry[1], 0);
        return bits.length && known === value ? [{text: bits.map(entry => entry[0]).join(" | "), current: true}] : [];
    }
    return ENUMS[name].map(entry => ({text: entry[0], current: value === entry[1], value: entry[1]}));
}

// QQmlTypeWrapper::virtualInstanceOf in Qt 6.12 checks the left operand's
// internal wrapper and native meta-object, not its JS prototype or properties.
// QtObject is a native type; do not use this as a proof for a specific getter.
function nativeBrand(value) {
    return value !== null && typeof value === "object" && value instanceof Qml.QtObject;
}

// The slot belongs to the inspector: an unbound, unobserved property of the
// exact inline QML type. Qt's QObject assignment checks the metatype before
// storing the pointer. Never assign a JS value that could require coercion.
function matchesInlineType(value, slot) {
    if (!nativeBrand(value))
        return false;
    try {
        slot.candidate = value;
        return slot.candidate === value;
    } catch (_) {
        return false;
    } finally {
        slot.candidate = null;
    }
}

// Reflection on opaque JS objects is forbidden. Only a read of a statically
// typed native value can carry type proof independently of a JS receipt.
function valueTag(value, part = {}) {
    if (value === null || typeof value !== "object")
        return "";
    if (nativeBrand(value))
        return "[object V4QObjectWrapper]";
    if (part.reflectionSafe !== true && !(part.native === true &&
        (VALUE_TYPES.includes(part.declaredType) || ["date", "url"].includes(part.declaredType))))
        return "";
    // The receipt excludes custom prototype paths. Also check the descriptor
    // as a second guard against a toStringTag accessor on a plain JS object.
    if (Object.getOwnPropertyDescriptor(value, Symbol.toStringTag))
        return "";
    return Object.prototype.toString.call(value);
}

function typeNameOf(value, part = {}) {
    const kind = typeof value;
    if (part.importedFile)
        return {name: "object", note: "JavaScript file"};
    if (value === null)
        return {name: "null", note: ""};
    if (kind === "number") {
        const note = enumNameFor(part);
        return {name: !note && part.declaredType === "int" ? "int" : "number", note};
    }
    if (kind !== "object")
        return {name: kind, note: ""};
    const declared = part.declaredType;
    const tag = valueTag(value, part);
    if (tag === "[object Date]")
        return {name: "Date", note: ""};
    if (tag === "[object Array]")
        return {name: "Array", note: ""};
    if (tag === "[object QMLValueTypeWrapper]" && VALUE_TYPES.includes(declared))
        return {name: declared, note: ""};
    if (declared === "url")
        return {name: "url", note: ""};
    if (tag === "[object V4QObjectWrapper]") {
        if (declared)
            return {name: declared, note: ""};
        for (const [name, type] of QML_TYPES) {
            if (value instanceof type)
                return {name, note: ""};
        }
    }
    return {name: !tag && declared && declared !== "var" ? declared : "object", note: ""};
}

function escapedCharacter(c) {
    switch (c) {
    case "\\": return "\\\\";
    case '"': return '\\"';
    case "\n": return "\\n";
    case "\t": return "\\t";
    default: return "\\u" + c.charCodeAt(0).toString(16).padStart(4, "0");
    }
}

function quoteText(text) {
    return '"' + text.replace(/[\\"\x00-\x1f\x7f-\x9f\u2028\u2029]/g, escapedCharacter) + '"';
}

function memberPath(path, name) {
    if (!path)
        return null;
    if (typeof name === "number")
        return path + "[" + name + "]";
    return /^[A-Za-z_$][\w$]*$/.test(name) ? path + "." + name : path + "[" + quoteText(name) + "]";
}

function numberLiteral(value) {
    return Object.is(value, -0) ? "-0" : String(value);
}

function displayLiteral(value, literal) {
    if (typeof value !== "number" || literal !== numberLiteral(value))
        return literal;
    if (!Number.isFinite(value) || Number.isInteger(value))
        return String(value);
    const rounded = value.toFixed(4).replace(/\.?0+$/, "");
    return rounded === "-0" ? "0" : rounded;
}

function hexByte(value) {
    return Math.round(255 * value).toString(16).padStart(2, "0");
}

function colorLiteral(value) {
    return value.a === 0 ? '"transparent"' : quoteText("#" + (value.a === 1 ? "" : hexByte(value.a)) + hexByte(value.r) + hexByte(value.g) + hexByte(value.b));
}

function urlLiteral(value, part) {
    if (valueTag(value, part) !== "[object Object]")
        return null;
    const reference = Qt.resolvedUrl("");
    if (Object.getPrototypeOf(value) !== Object.getPrototypeOf(reference) || Object.getOwnPropertyDescriptor(value, "toString") || value.toString !== reference.toString)
        return null;
    const text = reference.toString.call(value);
    return typeof text === "string" ? quoteText(text) : null;
}

// A null result is not copyable (the literal for a null value is "null").
function literalFor(value, part = {}) {
    const type = typeNameOf(value, part).name;
    switch (type) {
    case "number":
    case "int": {
        const choice = enumValuesFor(value, part).find(entry => entry.current);
        return choice ? choice.text : part.enumLiteral && !enumNameFor(part) ? part.enumLiteral : numberLiteral(value);
    }
    case "string": return quoteText(value);
    case "boolean": return value ? "true" : "false";
    case "null": return "null";
    case "undefined": return "undefined";
    case "color": return valueTag(value, part) === "[object QMLValueTypeWrapper]" ? colorLiteral(value) : null;
    case "url": return urlLiteral(value, part);
    default: return null;
    }
}

function checkedDateMethod(value, name) {
    return checkedBuiltinMethod(value, Date.prototype, name);
}

function abbreviatedDatePattern(pattern) {
    let quoted = false;
    return pattern.replace(/''|'|t+/g, token => {
        if (token === "'")
            quoted = !quoted;
        return !quoted && token[0] === "t" ? "t" : token;
    });
}

function dateWords(value, localeName, part = {}) {
    if (valueTag(value, part) !== "[object Date]")
        return null;
    const format = checkedDateMethod(value, "toLocaleString");
    if (!format)
        return null;
    const locale = typeof localeName === "string" && localeName ? Qt.locale(localeName) : Qt.locale();
    // The enum overload can delegate to the OS time locale, unlike the
    // explicit pattern overload. Use one locale and one zone token for both.
    const pattern = abbreviatedDatePattern(locale.dateTimeFormat(Quick.Locale.LongFormat));
    return {long: format.call(value, locale, pattern), short: format.call(value, locale, "ddd, MMM d, yyyy"), zone: format.call(value, locale, "t")};
}

function dateCopyRows(value) {
    const getTime = checkedDateMethod(value, "getTime");
    if (!getTime)
        return [];
    const stored = getTime.call(value);
    if (!Number.isFinite(stored))
        return [];
    const parts = [];
    for (const name of ["getFullYear", "getMonth", "getDate", "getHours", "getMinutes", "getSeconds", "getMilliseconds"]) {
        const getter = checkedDateMethod(value, name);
        if (!getter)
            return [];
        parts.push(getter.call(value));
    }
    const [year, month, day, hours, minutes, seconds, ms] = parts;
    const clock = hours || minutes || seconds || ms;
    const args = parts.slice(0, ms ? 7 : seconds ? 6 : clock ? 5 : 3);
    const iso = [String(year).padStart(4, "0"), String(month + 1).padStart(2, "0"), String(day).padStart(2, "0")].join("-");
    const time = clock ? "T" + String(hours).padStart(2, "0") + ":" + String(minutes).padStart(2, "0")
        + (seconds || ms ? ":" + String(seconds).padStart(2, "0") : "") + (ms ? "." + String(ms).padStart(3, "0") : "") : "";
    // Local components can lose the century or select the other DST instant.
    const js = new Date(...args).getTime() === stored ? args.join(", ") : String(stored);
    return [{text: "new Date(" + js + ")", label: "JavaScript"}, {text: quoteText(iso + time), label: "For a date property"}];
}

function fontSizeFields(value, part) {
    if (part.declaredType !== "font" || valueTag(value, part) !== "[object QMLValueTypeWrapper]")
        return null;
    // Qt installs this native formatter on the shared value-wrapper prototype.
    // The tag and source type are both needed: the prototype alone is not a font brand.
    const prototype = Object.getPrototypeOf(Qt.font({pointSize: 12}));
    if (Object.getPrototypeOf(value) !== prototype)
        return null;
    const formatter = ownDataProperty(prototype, "toString");
    if (!formatter || typeof formatter.value !== "function" || typeof value.family !== "string")
        return null;
    const formatted = formatter.value.call(value);
    const prefix = value.family + ",";
    if (typeof formatted !== "string" || !formatted.startsWith(prefix))
        return null;
    // Unlike the QML getters, QFont::toString holds both raw sizes. Strip the
    // checked family first, because it can contain commas.
    const match = /^(-?\d+(?:\.\d+)?(?:e[+-]?\d+)?),(-?\d+),/i.exec(formatted.slice(prefix.length));
    if (!match)
        return null;
    const pointSize = Number(match[1]);
    const pixelSize = Number(match[2]);
    return (pointSize === -1 && pixelSize > 0) || (Number.isFinite(pointSize) && pointSize > 0 && pixelSize === -1) ? {pointSize, pixelSize} : null;
}

function fontLiteral(value, part) {
    const sizes = fontSizeFields(value, part);
    if (!sizes)
        return null;
    const size = sizes.pixelSize > 0 ? "pixelSize" : "pointSize";
    const baseline = Qt.font({[size]: sizes[size]});
    const fields = ["family: " + quoteText(value.family), size + ": " + numberLiteral(sizes[size])];
    for (const name of FONT_FIELDS) {
        if (value[name] !== baseline[name])
            fields.push(name + ": " + literalFor(value[name], {ownerType: "font", propertyName: name}));
    }
    // `bold` is derived from `weight`; writing both can reset a custom weight.
    return "Qt.font({" + fields.join(", ") + "})";
}

function ownDataProperty(value, key) {
    const descriptor = Object.getOwnPropertyDescriptor(value, key);
    return descriptor && Object.prototype.hasOwnProperty.call(descriptor, "value") ? descriptor : null;
}

function objectKey(key) {
    if (key === "__proto__")
        return "[" + quoteText(key) + "]"; // An ordinary colon would set the prototype.
    return /^[A-Za-z_$][\w$]*$/.test(key) ? key : quoteText(key);
}

function isDataRecord(value, tag, part) {
    if (part.reflectionSafe !== true)
        return false;
    // Qt 6.12's QQmlVMEMetaObject::writeVarProperty detaches native map/hash
    // wrappers; writeKnownVarProperty converts without a containing object.
    // Detached VariantAssociationObject own keys/descriptors are normal JS
    // data, not a read back through the native property that supplied them.
    if (tag === "[object V4ReferenceObject]")
        return part.detachedVariant === true;
    return tag === "[object Object]" && [Object.prototype, null].includes(Object.getPrototypeOf(value));
}

function collectionLiteral(value, part, depth, ancestors) {
    const type = typeNameOf(value, part).name;
    if (value === null || typeof value !== "object" || type === "color")
        return literalFor(value, part);
    if (part.reflectionSafe !== true || depth < 1 || ancestors.includes(value))
        return null;
    const tag = valueTag(value, part);
    const list = tag === "[object Array]";
    if (list ? Object.getPrototypeOf(value) !== Array.prototype : !isDataRecord(value, tag, part))
        return null;
    if (Object.getOwnPropertySymbols(value).length)
        return null;
    const next = ancestors.concat([value]);
    const entries = [];
    // QV4's Object.keys reads enumerable values while enumerating. Own-name
    // enumeration followed by descriptors does not invoke plain accessors.
    const keys = Object.getOwnPropertyNames(value);
    if (list) {
        const length = ownDataProperty(value, "length").value;
        if (keys.length !== length + 1)
            return null;
    }
    for (const key of keys) {
        const descriptor = Object.getOwnPropertyDescriptor(value, key);
        if (!descriptor.enumerable)
            continue;
        if (!Object.prototype.hasOwnProperty.call(descriptor, "value") || (list && key !== String(entries.length)))
            return null;
        const literal = collectionLiteral(descriptor.value, {reflectionSafe: true}, depth - 1, next);
        if (literal === null)
            return null;
        entries.push(list ? literal : objectKey(key) + ": " + literal);
    }
    return list ? "[" + entries.join(", ") + "]" : "{" + entries.join(", ") + "}";
}

function wholeLiteralFor(value, part = {}) {
    const type = typeNameOf(value, part).name;
    const tag = valueTag(value, part);
    if (type === "Date" && tag === "[object Date]")
        return dateCopyRows(value);
    let text = null;
    if (type === "font" && tag === "[object QMLValueTypeWrapper]")
        text = fontLiteral(value, part);
    else if (Object.prototype.hasOwnProperty.call(COORDINATES, type) && tag === "[object QMLValueTypeWrapper]")
        text = "Qt." + type + "(" + COORDINATES[type].map(name => numberLiteral(value[name])).join(", ") + ")";
    else if (type === "Array" || type === "object")
        text = collectionLiteral(value, part, MAX_COPY_DEPTH, []);
    return text === null ? [] : [{text, label: "JavaScript"}];
}

function typeHint(hints, origin, name) {
    const separator = origin.startsWith("qt:") ? "/" : ":";
    const key = origin + separator + (origin === "js" && name === "object" ? "Object" : name);
    return hints && Object.prototype.hasOwnProperty.call(hints, key) ? hints[key] : null;
}

function checkedBuiltinMethod(value, prototype, name) {
    const ref = ownDataProperty(prototype, name)?.value;
    if (typeof ref !== "function")
        return null;
    const own = Object.getOwnPropertyDescriptor(value, name);
    // Do not read through an accessor when checking the method's identity.
    return (own ? own.value === ref : Object.getPrototypeOf(value) === prototype) ? ref : null;
}

function methodState(classification, paramCount) {
    if (classification === "changes")
        return "sideEffects";
    return classification === "reads" ? (paramCount === 0 ? "run" : "needsArgs") : "unchecked";
}

function methodSignature(name, params) {
    return name + "(" + params.join(", ") + ")";
}

function callLiteral(path, name, params) {
    if (!path)
        return methodSignature(name, params);
    return path + (/^[A-Za-z_$][\w$]*$/.test(name) ? "." + name : "[" + quoteText(name) + "]") + "(" + params.join(", ") + ")";
}

function methodRow(name, declaration) {
    const params = declaration?.params ?? [];
    return {name, params, kind: "method", signature: methodSignature(name, params), state: methodState(declaration?.effect, params.length)};
}

function orderMembers(rows, favourites, declared = []) {
    const priority = new Map();
    for (const name of favourites.concat(declared)) {
        if (!priority.has(name))
            priority.set(name, priority.size);
    }
    return rows.map((row, index) => ({row, rank: priority.get(row.name) ?? priority.size + Number(row.name.startsWith("_")), index}))
        .sort((a, b) => a.rank - b.rank || a.index - b.index).map(entry => entry.row);
}

function builtinPrototype(typeName, tag) {
    if (typeName === "Date" && tag === "[object Date]")
        return Date.prototype;
    if (typeName === "Array" && tag === "[object Array]")
        return Array.prototype;
    if (typeName === "String" && tag === "[object String]")
        return String.prototype;
    if (typeName === "Number" && tag === "[object Number]")
        return Number.prototype;
    if (typeName === "object" && tag === "[object Object]")
        return Object.prototype;
    return null;
}

function prototypeMethodRows(typeName, prototype) {
    const table = JS_METHODS[typeName];
    const rows = Object.getOwnPropertyNames(prototype)
        .filter(name => name !== "constructor" && typeof ownDataProperty(prototype, name)?.value === "function")
        .map(name => methodRow(name, table[name]));
    return orderMembers(rows, Object.keys(table).filter(name => methodState(table[name].effect, table[name].params.length) === "run"));
}

function runReader(value, name, typeName, sourceInfo = {}) {
    const tag = valueTag(value, sourceInfo);
    const prototype = builtinPrototype(typeName, tag);
    try {
        if (!sourceInfo.importedFile && prototype) {
            const table = JS_METHODS[typeName === "object" ? "Object" : typeName];
            const declaration = table[name];
            if (methodState(declaration?.effect, declaration?.params.length) !== "run")
                return {state: "unchecked"};
            const reader = checkedBuiltinMethod(value, prototype, name);
            if (!reader)
                return {state: "unchecked"};
            if (typeName === "Array" && (!wholeLiteralFor(value, sourceInfo).length || !checkedBuiltinMethod(value, Array.prototype, "join")))
                return {state: "unchecked"};
            return {state: "result", value: reader.call(value)};
        }
        const declaration = sourceInfo.methods?.find(row => row.name === name);
        if (methodState(declaration?.effect, declaration?.params.length) === "run") {
            const reader = sourceInfo.importedFile && sourceInfo.importReceiverProven
                ? ownDataProperty(value, name)?.value
                : tag === "[object V4QObjectWrapper]" ? passiveRead(value, name, sourceInfo).value : undefined;
            if (typeof reader === "function")
                return {state: "result", value: reader.call(value)};
        }
        return {state: "unchecked"};
    } catch (_) {
        return {state: "error"};
    }
}

// The view owner supplies its visible method names for this refresh, not the
// whole method table. No results survive the call or become part of a cache.
function safeResults(value, typeName, methods, visible, sourceInfo) {
    const results = Object.create(null);
    for (const row of methods) {
        if (row.state === "run" && visible.includes(row.name))
            results[row.name] = runReader(value, row.name, typeName, sourceInfo);
    }
    return results;
}

function jsMemberRows(value, typeName) {
    const properties = [];
    const methods = [];
    const list = typeName === "Array";
    const length = list ? ownDataProperty(value, "length")?.value : undefined;
    if (list)
        properties.push({name: "length", kind: "property", value: length});
    for (const key of Object.getOwnPropertyNames(value)) {
        const descriptor = Object.getOwnPropertyDescriptor(value, key);
        if (!descriptor.enumerable || (list && (!/^(0|[1-9]\d*)$/.test(key) || Number(key) >= length)))
            continue;
        const data = ownDataProperty(value, key);
        const name = list ? "[" + key + "]" : key;
        if (!list && data && typeof data.value === "function")
            methods.push(methodRow(name));
        else
            properties.push({name, key, kind: "property", value: data?.value, state: data ? "value" : "unchecked"});
    }
    return {properties, methods};
}

function nativeMemberRows(value, typeName, isObject, sourceInfo) {
    const properties = [];
    const functionNames = [];
    const names = Object.getOwnPropertyNames(value);
    const custom = sourceInfo.methods ?? [];
    const item = isObject && value instanceof Quick.Item;
    const native = NATIVE_METHODS[item ? "Item" : typeName];
    const fontSizes = typeName === "font" ? fontSizeFields(value, sourceInfo) : null;
    for (const name of names) {
        if (["__pgLoc", "__pgDeclaration", "__pgId", "__pgCall", "__pgCalls", "__pgOptional"].includes(name) || (name === "objectName" && !sourceInfo.panel))
            continue;
        if (isObject && (sourceInfo.signals?.includes(name) || (name.endsWith("Changed") && names.includes(name.slice(0, -7)))))
            continue;
        if (isObject && (custom.some(row => row.name === name) || ownDataProperty(native ?? {}, name))) {
            functionNames.push(name);
            continue;
        }
        if (isObject && sourceInfo.nativeProperties && !sourceInfo.nativeProperties.includes(name) &&
            !sourceInfo.properties?.includes(name) && name !== "objectName")
            continue;
        if (typeName === "font" && (name === "pointSize" || name === "pixelSize")) {
            properties.push({name, kind: "property", value: fontSizes?.[name], state: fontSizes ? "value" : "unchecked", aside: fontSizes?.[name] === -1 ? "not set" : ""});
            continue;
        }
        const read = isObject ? passiveRead(value, name, sourceInfo) : {state: "value", value: value[name]};
        if (typeof read.value === "function")
            functionNames.push(name);
        else
            properties.push({name, kind: "property", value: read.value, state: read.state});
    }
    const methods = [];
    for (const row of custom) {
        if (functionNames.includes(row.name))
            methods.push(methodRow(row.name, row));
    }
    for (const name of Object.keys(native ?? {})) {
        if (!methods.some(row => row.name === name))
            methods.push(methodRow(name, native[name]));
    }
    for (const name of sourceInfo.properties ?? []) {
        if (functionNames.includes(name) && !methods.some(row => row.name === name) && !sourceInfo.signals?.includes(name))
            methods.push(methodRow(name));
    }
    const readers = methods.filter(row => row.state === "run").map(row => row.name);
    const fav = FAVOURITES[typeName] ?? (item ? FAVOURITES.Item : []);
    const declared = custom.map(row => row.name);
    return {properties: orderMembers(properties, fav, sourceInfo.properties ?? []), methods: orderMembers(methods, readers, declared.concat(item ? ITEM_CARD_METHODS : []))};
}

function membersOf(value, typeName, sourceInfo = {}) {
    if (sourceInfo.importedFile)
        return {properties: [], methods: (sourceInfo.methods ?? []).map(row => methodRow(row.name, row))};
    const tag = valueTag(value, sourceInfo);
    if (typeName === "Date" && tag === "[object Date]")
        return {stored: checkedDateMethod(value, "getTime")?.call(value), properties: [], methods: prototypeMethodRows(typeName, Date.prototype)};
    if (tag === "[object V4QObjectWrapper]" || (tag === "[object QMLValueTypeWrapper]" && VALUE_TYPES.includes(typeName)))
        return nativeMemberRows(value, typeName, tag === "[object V4QObjectWrapper]", sourceInfo);
    if (sourceInfo.reflectionSafe === true && ((typeName === "Array" && tag === "[object Array]") ||
        (typeName === "object" && isDataRecord(value, tag, sourceInfo)))) {
        const rows = jsMemberRows(value, typeName);
        if (typeName === "Array")
            rows.methods = rows.methods.concat(prototypeMethodRows(typeName, Array.prototype));
        return rows;
    }
    return {state: "unchecked", properties: [], methods: []};
}

function filterMembers(rows, text) {
    const needle = text.toLowerCase();
    if (!needle)
        return {rows, total: rows.length};
    const filtered = [];
    for (const row of rows) {
        const start = (row.name ?? "").toLowerCase().indexOf(needle);
        const children = row.children ? filterMembers(row.children, text).rows : [];
        if (start >= 0 || children.length)
            filtered.push(Object.assign({}, row, {children, match: start < 0 ? null : {start, length: text.length}}));
    }
    return {rows: filtered, total: rows.length};
}

function readChain(value, chain, partFor, part = {}) {
    for (const name of chain) {
        if (value === null || value === undefined)
            return {state: "value", value: undefined, part: {}};
        const tag = valueTag(value, part);
        let next;
        if (tag === "[object V4QObjectWrapper]") {
            if (!Object.getOwnPropertyNames(value).includes(name))
                return {state: "missing"};
            const read = passiveRead(value, name, part);
            if (read.state !== "value")
                return read;
            next = read.value;
        } else if (tag === "[object QMLValueTypeWrapper]" && VALUE_TYPES.includes(part.declaredType)) {
            if (!Object.getOwnPropertyNames(value).includes(name))
                return {state: "missing"};
            next = value[name];
        } else if ((tag && part.reflectionSafe === true) || typeof value === "string") {
            const descriptor = Object.getOwnPropertyDescriptor(value, name);
            if (!descriptor)
                return {state: "missing"};
            if (!Object.prototype.hasOwnProperty.call(descriptor, "value"))
                return {state: "unchecked"};
            next = descriptor.value;
        } else {
            return {state: "unchecked"};
        }
        part = partFor(value, part, name, next);
        value = next;
    }
    return {state: "value", value, part};
}

function repeatedValue(values) {
    if (!values.length)
        return null;
    const value = values[0];
    return {value, varies: values.some(other => value !== other && !(Number.isNaN(value) && Number.isNaN(other)))};
}
