from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from generate_service_effects import service_effects


class ServiceEffectsTests(unittest.TestCase):
    def test_returned_methods_track_closure_helpers_and_receiver_identity(self):
        sources = {"Services/Test/Example.qml": '''pragma Singleton
import QtQuick
Item {
    id: root
    property int counter: 0
    function editor() {
        function record() { root.counter++; }
        return {
            submit: function() { record(); },
            read: function() { return root.counter; }
        };
    }
    function viewer() { return { submit: function() { return 1; } }; }
    function run(fallback) { const e = fallback || root.editor(); e.submit(); }
    function look() { return root.editor().read(); }
    function harmless() { viewer().submit(); }
}'''}
        self.assertEqual(service_effects(sources), {"qs.Services.Test": {"Example": ["run"]}})
        from generate_service_effects import effect_tables
        self.assertEqual(effect_tables(sources)[1], {"qs.Services.Test": {"Example": {"editor": ["submit"]}}})

    def test_state_local_values_and_receiver_specific_call_cycles(self):
        sources = {"Services/Test/Example.qml": '''pragma Singleton
import QtQuick
Item {
    id: root
    property var values: []
    function addLabel(label) { return label + "!"; }
    function scratch(values) { let a = []; a.push(values); return a; }
    function scratchAgain() { let values = []; values.push(1); }
    function replace() { values = []; }
    function collect() { const items = root.values; items.push(1); }
    function step() { root.finish(); }
    function finish() { step(); collect(); }
    function readOne() { return readTwo(); }
    function readTwo() { return readOne(); }
    function unrelated() { return reader.finish(); }
    Item { id: reader; function finish() { return 1; } }
    Component.onCompleted: root.replace()
}'''}
        self.assertEqual(service_effects(sources), {
            "qs.Services.Test": {"Example": ["collect", "finish", "replace", "step"]},
        })

    def test_loader_receiver_dispatch_across_files(self):
        sources = {
            "Services/Test/Example.qml": '''pragma Singleton
import QtQuick
Item {
    id: root
    property var backend: null
    function advance() { backend.advance(); }
    function read() { return backend.read(); }
    Component.onCompleted: selection.sourceComponent = choice
    Loader { id: selection; onLoaded: { root.backend = item; } }
    Component { id: choice; Bridge {} }
}''',
            "Services/Test/Bridge.qml": '''import QtQuick
Item {
    Loader { id: concrete; source: "Impl.qml" }
    function advance() { concrete.item.advance(); }
    function read() { return concrete.item.read(); }
}''',
            "Services/Test/Impl.qml": '''import QtQuick
Item {
    property int position: 0
    function advance() { position++; }
    function read() { return position; }
}''',
        }
        self.assertEqual(service_effects(sources), {"qs.Services.Test": {"Example": ["advance"]}})

    def test_native_methods_are_qualified_by_imported_receiver(self):
        sources = {"Services/Test/Example.qml": '''pragma Singleton
import QtQuick
import Quickshell as QS
import DBus as Bus
Item {
    Bus.DBus { id: handle }
    Item { id: local; function call() { return 1; } }
    function arrange() { QS.Quickshell.execDetached(["example"]); }
    function send() { handle.call("Send", []); }
    function read() { return local.call(); }
}'''}
        self.assertEqual(service_effects(sources), {"qs.Services.Test": {"Example": ["arrange", "send"]}})


if __name__ == "__main__":
    unittest.main()
