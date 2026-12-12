import QtQuick
import QtTest
import "../editor/CardState.js" as Card
import "../editor/DrawerState.js" as Drawer
import "../editor/Documents.js" as Documents
import "../editor/InspectionSource.js" as Inspection
import "../editor/ValuePresentation.js" as Presentation

TestCase {
    name: "DrawerState"

    function test_state() {
        const empty = Drawer.drawerAfter(null, {kind: "reset"});
        const library = Drawer.drawerAfter(empty, {kind: "library"});
        const text = "Item { width: root.theme.x; height: root.theme.y }";
        const target = Object.assign({key: "clock"}, Card.targetAt("Panel.qml", text, text.indexOf("theme")));
        const folds = ["date"];
        const event = {kind: "details", target, folds};
        const details = Drawer.drawerAfter(library, event);
        compare(details.view, "details");
        compare(details.returnTo, "library");
        folds.push("later");
        compare(details.details.folds, ["date"]);
        compare(Drawer.drawerAfter(details, {kind: "close"}), library);
        compare(Drawer.drawerAfter(empty, event).returnTo, "");
        compare(Drawer.drawerAfter(details, {kind: "library"}), library);
        compare(Drawer.drawerAfter(details, {kind: "reset"}), empty);
        compare(Drawer.drawerAfter(library, {kind: "close"}), empty);
        const filtered = Drawer.drawerAfter(details, {kind: "update", patch: {filter: "font"}});
        compare(Drawer.drawerAfter(filtered, event).details.filter, "font");
        const elsewhere = Object.assign({}, event, {target: Object.assign({}, target, {key: "another"})});
        const replaced = Drawer.drawerAfter(filtered, elsewhere);
        compare(replaced.details.filter, "");
        compare(replaced.returnTo, "library");
    }

    function test_anchor() {
        const before = "Item {\n id: root\n width: root.theme.x\n height: root.theme.y\n Item { width: root.theme.x }\n}";
        const target = Card.targetAt("Panel.qml", before, before.indexOf("theme"));
        const shifted = Drawer.moveTarget(target, "// header\n" + before);
        compare(shifted.part.start, target.part.start + 10);
        compare(shifted.location, "Panel.qml:2");
        const retargeted = Drawer.moveTarget(target, before.replace("width: root.theme.x\n", "width: 1\n"));
        compare(retargeted.part.start, retargeted.text.indexOf("root.theme"));
        const removed = Drawer.moveTarget(retargeted, retargeted.text.replace("height: root.theme.y", 'height: "root.theme"'));
        compare(removed.removed, true);
        compare(removed.path, "root.theme");
        compare(Drawer.moveTarget(removed, before), removed);
    }

    function test_markedMember() {
        const empty = Drawer.drawerAfter(null, {kind: "reset"});
        const text = "Item { width: root.theme.x }";
        const target = Object.assign({key: "clock"}, Card.targetAt("Panel.qml", text, text.indexOf("theme")));
        const event = {kind: "details", target, folds: []};
        const open = Drawer.drawerAfter(empty, event);
        const filtered = Drawer.drawerAfter(open, {kind: "update", patch: {filter: "font"}});
        const markedKey = Presentation.memberRowKey(target.path, "p", "x");
        const marked = Drawer.drawerAfter(filtered, Object.assign({}, event, {markedKey}));
        compare(marked.details.filter, "");
        compare(marked.details.markedKey, markedKey);
        compare(marked.details.pendingReveal, markedKey);
        const revealed = Drawer.drawerAfter(marked, {kind: "revealed", details: marked.details});
        compare(revealed.details.markedKey, markedKey);
        compare(revealed.details.pendingReveal, "");
        compare(Drawer.drawerAfter(revealed, {kind: "update", patch: {filter: "y"}}).details.pendingReveal, "");
        compare(Drawer.drawerAfter(marked, {kind: "close"}).details, null);
        const replaced = Drawer.drawerAfter(marked, Object.assign({}, event, {target: Object.assign({}, target, {key: "other"})}));
        compare(replaced.details.markedKey, "");
        compare(replaced.details.pendingReveal, "");
        compare(Drawer.drawerAfter(replaced, {kind: "revealed", details: marked.details}), replaced);
    }

    function test_geometry() {
        compare(Drawer.codeInset("library", 820, 440, 1), 0);
        compare(Drawer.codeInset("details", 820, 440, 1), 440);
        compare(Drawer.codeInset("details", 759, 440, 1), 0);
        compare(Drawer.revealOffset(20, 100, 320, 30, 100), 30);
        compare(Drawer.revealOffset(304, 341, 320, 30, 100), 51);
        compare(Drawer.revealOffset(-10, 50, 320, 30, 100), 20);
    }

    function test_filter() {
        const rows = [{kind: "member", name: "theme", open: true, depth: 0},
            {kind: "member", name: "fontSize", depth: 1},
            {kind: "member", name: "date", open: true, depth: 0},
            {kind: "method", name: "getMonth", depth: 1},
            {kind: "member", name: "currentFONT", depth: 0}];
        const filtered = Presentation.filterRows(rows, "FONT");
        compare(filtered.map(row => row.name), ["theme", "fontSize", "currentFONT"]);
        compare(filtered.map(row => row.match?.start ?? -1), [-1, 0, 7]);
        compare(Presentation.filterRows(rows, "missing"), []);
        const value = {currentFont: 10, height: 22};
        const model = Presentation.present({state: "value", value, part: {reflectionSafe: true}}, {path: "theme"}, {panel: true, filter: "font"});
        const headings = model.rows.filter(row => row.kind === "heading");
        compare(headings.map(row => row.count), ["1 of 2", "0 of 0"]);
        verify(model.rows.some(row => row.text === "No names match"));
    }

    function test_readOnly() {
        const path = "Services/Type.qml";
        const source = "Item { width: 42 }";
        const texts = {[path]: source, "unindexed.qml": "unavailable"};
        const types = Inspection.shellTypes({[path]: source});
        compare(Inspection.indexedShellText(types, texts, path), source);
        compare(Inspection.indexedShellText(types, texts, "unindexed.qml"), undefined);
        compare(Inspection.indexedShellText(types, texts, "../Type.qml"), undefined);
        const editable = Documents.select(Documents.empty(), "clock", path, "Clock", 1);
        const reference = Documents.select(editable.state, "clock", path, "Clock", 1, "shell");
        const loaded = Documents.settle(reference.state, reference.read, {ok: true, value: source});
        const tab = loaded.tabs[Documents.activeIndex(loaded)];
        compare(tab.readOnly, true);
        compare(loaded.tabs.length, 2);
        compare(Documents.edit(loaded, tab.request, "overwritten"), loaded);
        compare(Documents.refresh(loaded, () => 2).reads.map(row => row.kind), ["source"]);
        compare(Documents.removeFile(loaded, "clock", path).tabs, [tab]);
        compare(Documents.close(loaded, tab.request).active, editable.state.active);
    }
}
