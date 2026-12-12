.pragma library
.import "SourceMarkers.js" as Markers

function isModifierKey(key) {
    return key === Qt.Key_Control || key === Qt.Key_Shift || key === Qt.Key_Alt ||
        key === Qt.Key_AltGr || key === Qt.Key_Meta;
}

const dwell = 600;
const leave = 300;
const restDistance = 3;
const refresh = 1000;
const copied = 1500;
const closeReasons = Object.freeze({leftPart: "left part", leftCard: "left card", otherPart: "other part",
    scroll: "scroll", edit: "edit", press: "press", key: "key", focus: "focus", source: "source",
    blocked: "blocked", hidden: "hidden", destroyed: "destroyed", link: "link", unavailable: "unavailable",
    drawer: "drawer", details: "details"});

function closed(reason, wasOpen, now, previousTime, previousReason) {
    return wasOpen ? {time: now, reason} : {time: previousTime, reason: previousReason};
}

function targetAt(file, text, offset, analysis) {
    if (!file.endsWith(".qml") || offset < 0 || offset >= text.length)
        return null;
    const {line, column} = analysis?.positionAt(offset) ?? targetPosition(text, offset);
    const part = Markers.partAt(text, line, column, analysis);
    if (!part)
        return null;
    const location = Markers.declarationAt(text, line, analysis?.declarations);
    const expression = text.slice(part.start, part.end);
    return {file, text, part, location: location ? file + ":" + location.line : "", expression,
        path: part.kind === "call" ? text.slice(part.start, part.argsStart).replace(/\s+$/, "") + "(...)" : expression};
}

function targetPosition(text, offset) {
    const lines = text.slice(0, offset).split(/\r\n|\r|\n/);
    return {line: lines.length, column: lines[lines.length - 1].length + 1};
}

function samePart(a, b) {
    return !!a && !!b && a.file === b.file && a.text === b.text && a.part.start === b.part.start && a.part.end === b.part.end;
}

function moved(a, b) {
    return Math.hypot(a.x - b.x, a.y - b.y) >= restDistance;
}

function placement(part, width, height, wantedWidth, wantedHeight, margin, gap, inset, aboveBefore) {
    const bounded = Math.max(0, Math.min(wantedWidth, width - 2 * margin));
    const below = Math.max(0, Math.min(height - 2 * margin, height - margin - part.y - part.height - gap));
    const above = Math.max(0, Math.min(height - 2 * margin, part.y - gap - margin));
    const up = aboveBefore === true || (aboveBefore !== false && wantedHeight > below && (wantedHeight <= above || above > below));
    const room = up ? above : below;
    const cardHeight = Math.min(wantedHeight, room);
    return {x: Math.max(margin, Math.min(part.x - inset, width - margin - bounded)),
        y: up ? part.y - gap - cardHeight : part.y + part.height + gap,
        width: bounded, height: cardHeight, room, above: up};
}

function contains(box, point) {
    return box.width > 0 && box.height > 0 && point.x >= box.x && point.x <= box.x + box.width &&
        point.y >= box.y && point.y <= box.y + box.height;
}

// Slice the convex hull of the part and card at the pointer's y. The sides
// flare toward the wider rectangle, so a diagonal approach can cross code
// on the same line without abandoning the card, but a lateral exit can swap.
function pointerZone(part, card, point) {
    if (contains(card, point))
        return "card";
    if (contains(part, point))
        return "part";
    if (part.width <= 0 || part.height <= 0 || card.width <= 0 || card.height <= 0)
        return "";
    const top = card.above ? card : part;
    const bottom = card.above ? part : card;
    const bottomEnd = bottom.y + bottom.height;
    if (point.y < top.y || point.y > bottomEnd)
        return "";
    const blend = (a, b, start, end) => end > start ? a + (b - a) * Math.max(0, Math.min(1, (point.y - start) / (end - start))) : a;
    const edge = (a, b, flaresAbove) => blend(a, b, flaresAbove ? top.y + top.height : top.y,
        flaresAbove ? bottomEnd : bottom.y);
    const rightTop = top.x + top.width;
    const rightBottom = bottom.x + bottom.width;
    const left = edge(top.x, bottom.x, top.x < bottom.x);
    const right = edge(rightTop, rightBottom, rightTop > rightBottom);
    return left <= point.x && point.x <= right ? "corridor" : "";
}

function toggleFold(folds, key, open) {
    return open ? (folds.includes(key) ? folds : folds.concat([key])) : folds.filter(value => value !== key);
}

function actionable(row, includeName = true) {
    return row?.copy != null || (includeName && row?.copyName != null) || !!row?.link || !!row?.detailsTarget || !!row?.fold || row?.kind === "more";
}

function stepRow(rows, index, direction) {
    for (let step = 1; step <= rows.length; ++step) {
        const next = (index + direction * step + rows.length) % rows.length;
        if (actionable(rows[next]))
            return next;
    }
    return -1;
}

function parentRow(rows, index) {
    const depth = rows[index]?.depth ?? 0;
    for (let i = index - 1; depth && i >= 0; --i)
        if (rows[i].open && rows[i].depth === depth - 1)
            return i;
    return -1;
}
