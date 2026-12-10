.pragma library
.import QtQuick as Quick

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

// Reflection on opaque JS objects is forbidden. A typed QML read can carry
// native provenance separately from the revision's JS reflection receipt.
function valueTag(value, part = {}) {
    if (value === null || typeof value !== "object" || !(part.native === true || part.reflectionSafe === true))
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

function numberLiteral(value) {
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
    const ref = Date.prototype[name];
    const own = Object.getOwnPropertyDescriptor(value, name);
    // Avoid a lookup through an instance accessor. Inherited built-ins must
    // come from the actual Date prototype rather than a custom prototype.
    return (own ? own.value === ref : Object.getPrototypeOf(value) === Date.prototype && value[name] === ref) ? ref : null;
}

function dateWords(value, localeName, part = {}) {
    if (valueTag(value, part) !== "[object Date]")
        return null;
    const format = checkedDateMethod(value, "toLocaleString");
    if (!format)
        return null;
    const locale = typeof localeName === "string" && localeName ? Qt.locale(localeName) : Qt.locale();
    return {long: format.call(value, locale, Quick.Locale.LongFormat), short: format.call(value, locale, "ddd, MMM d, yyyy"), zone: format.call(value, locale, "t")};
}

function dateCopyRows(value) {
    const parts = [];
    for (const name of ["getFullYear", "getMonth", "getDate", "getHours", "getMinutes", "getSeconds", "getMilliseconds"]) {
        const getter = checkedDateMethod(value, name);
        if (!getter)
            return [];
        parts.push(getter.call(value));
    }
    if (!Number.isFinite(parts[0]))
        return [];
    const [year, month, day, hours, minutes, seconds, ms] = parts;
    const clock = hours || minutes || seconds || ms;
    const args = parts.slice(0, ms ? 7 : seconds ? 6 : clock ? 5 : 3);
    const iso = [String(year).padStart(4, "0"), String(month + 1).padStart(2, "0"), String(day).padStart(2, "0")].join("-");
    const time = clock ? "T" + String(hours).padStart(2, "0") + ":" + String(minutes).padStart(2, "0") + (seconds ? ":" + String(seconds).padStart(2, "0") : "") : "";
    return [{text: "new Date(" + args.join(", ") + ")", label: "JavaScript"}, {text: quoteText(iso + time), label: "For a date property"}];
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

function collectionLiteral(value, part, depth, ancestors) {
    const type = typeNameOf(value, part).name;
    if (value === null || typeof value !== "object" || type === "color")
        return literalFor(value, part);
    if (part.reflectionSafe !== true || depth < 1 || ancestors.includes(value))
        return null;
    const tag = valueTag(value, part);
    const list = tag === "[object Array]";
    if (!list && tag !== "[object Object]")
        return null;
    if (!list && Object.getPrototypeOf(value) !== Object.prototype && Object.getPrototypeOf(value) !== null)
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
    const key = origin + ":" + (origin === "js" && name === "object" ? "Object" : name);
    return hints && Object.prototype.hasOwnProperty.call(hints, key) ? hints[key] : null;
}
