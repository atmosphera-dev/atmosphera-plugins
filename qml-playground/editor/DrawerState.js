.pragma library
.import "CardState.js" as Card
.import "InspectionSource.js" as Inspection

function drawerAfter(state, event) {
    switch (event.kind) {
    case "library": return {view: "library", details: null, returnTo: ""};
    case "details": return {view: "details", returnTo: state.view === "library" ? "library" : state.returnTo,
        details: {target: event.target, folds: event.folds.slice(),
            filter: !event.markedKey && sameTarget(state.details?.target, event.target) ? state.details.filter : "",
            markedKey: event.markedKey ?? "", pendingReveal: event.markedKey ?? ""}};
    case "revealed": return state.details === event.details && state.details?.pendingReveal
        ? drawerAfter(state, {kind: "update", patch: {pendingReveal: ""}}) : state;
    case "close": return {view: state.returnTo, details: null, returnTo: ""};
    case "update": return state.view === "details" ? Object.assign({}, state, {details: Object.assign({}, state.details, event.patch)}) : state;
    default: return {view: "", details: null, returnTo: ""};
    }
}

function sameTarget(a, b) {
    return Card.samePart(a, b) && a.key === b.key;
}

function codeInset(view, bodyWidth, drawerWidth, scale) {
    return view === "details" && bodyWidth >= drawerWidth + 320 * scale ? drawerWidth : 0;
}

function revealOffset(left, right, viewport, current, maximum) {
    return Math.max(0, Math.min(maximum, current + Math.min(left, Math.max(0, right - viewport))));
}

function changedSpan(before, after) {
    let start = 0, end = before.length, newEnd = after.length;
    while (start < end && start < newEnd && before[start] === after[start])
        ++start;
    while (end > start && newEnd > start && before[end - 1] === after[newEnd - 1]) {
        --end;
        --newEnd;
    }
    return {start, end, newEnd, delta: newEnd - end};
}

function moveTarget(target, text) {
    if (target.text === text || target.removed)
        return target;
    const removed = Object.assign({}, target, {text, removed: true});
    const span = changedSpan(target.text, text);
    const oldOwner = Inspection.declarationForPart(Inspection.describe(target.file, target.text), target.part);
    if (!oldOwner)
        return removed;
    const ownerOffset = oldOwner.offset + (span.end <= oldOwner.offset ? span.delta : 0);
    const source = Inspection.describe(target.file, text);
    const owner = source.objects.find(row => row.offset === ownerOffset && row.type === oldOwner.type && row.id === oldOwner.id);
    if (!owner)
        return removed;
    const needle = target.text.slice(target.part.start, target.part.end);
    const expected = target.part.start + (span.end <= target.part.start ? span.delta : 0);
    const touched = span.start < target.part.end && span.end > target.part.start;
    let nearest = null;
    // Only rebind to a parsed part of the same kind in this declaration,
    // never to a comment, string fragment, longer name or nested object.
    let start = touched ? text.indexOf(needle, owner.offset) : expected;
    while (start >= owner.offset && start + needle.length <= owner.end) {
        if (text.startsWith(needle, start)) {
            for (let offset = start; offset < start + needle.length; ++offset) {
                const next = Card.targetAt(target.file, text, offset);
                if (next?.part.start === start && next.part.end === start + needle.length && next.part.kind === target.part.kind &&
                    Inspection.declarationForPart(source, next.part) === owner) {
                    if (!nearest || Math.abs(start - expected) < Math.abs(nearest.part.start - expected))
                        nearest = next;
                    break;
                }
            }
        }
        if (!touched)
            break;
        start = text.indexOf(needle, start + needle.length);
    }
    return nearest ? Object.assign({}, target, nearest) : removed;
}
