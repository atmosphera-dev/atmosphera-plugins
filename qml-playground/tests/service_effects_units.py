from pathlib import Path
import sys
import unittest
from unittest.mock import Mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from generate_service_effects import effect_tables, function_receipts, include_singleton_inventory, service_effects, source_paths, supported_release_refs
from preview_admission import shell_mutator


class FunctionReceiptTests(unittest.TestCase):
    def test_function_receipts(self):
        functions, reflections = function_receipts({
            "Services/Demo.qml": '''import QtQuick
Item {
    property int count: 1
    function read() { return count }
    function bump() { ++count }
    function stamp() { console.log(count) }
}''',
            "Services/Danger.js": "function factory() { return new Proxy({}, {}) }",
        })
        self.assertEqual(functions, {"Services/Demo.qml": {"2:1.read": "reads", "2:1.bump": "changes"}})
        self.assertEqual(reflections, {"Services/Demo.qml": True, "Services/Danger.js": False})

    def test_source_paths(self):
        self.assertEqual(source_paths(b"A.qml\0a b.js\0x.png\0", (".qml", ".js")), ["A.qml", "a b.js"])


class ServiceEffectsTests(unittest.TestCase):
    def test_generated_wallpaper_service_classifies_supported_writes(self):
        module, service = "qs.Services.UI", "WallpaperService"
        self.assertTrue(shell_mutator(module, service, ["translateModels"]))
        self.assertTrue(shell_mutator(module, service, ["relabelModels"]))
        self.assertFalse(shell_mutator(module, service, ["wallpaperSnapshot"]))

    def test_script_parameter_writes_follow_owned_arguments_not_local_copies(self):
        sources = {
            "Services/Test/Example.qml": '''pragma Singleton
import QtQuick
import "../../Helpers/Model.js" as Model
Item {
    property var rows: []
    function refresh() { Model.forward("name", rows); }
    function snapshot() { return Model.copy(rows); }
    function scratch() { const local = []; Model.forward("name", local); }
    function shadow() { const Model = { forward: function() {} }; Model.forward("name", rows); }
}''',
            "Helpers/Model.js": '''.pragma library
.import "Write.js" as Write
function forward(label, rows) { Write.update(rows, label); }
function copy(rows) { const result = {}; result.length = rows.length; return result; }
''',
            "Helpers/Write.js": '''.pragma library
function update(rows, label) { const model = rows; model.setProperty(0, "name", label); }
''',
        }
        self.assertEqual(service_effects(sources), {"qs.Services.Test": {"Example": ["refresh"]}})

    def test_supported_releases_retain_service_and_returned_writes(self):
        path = "Services/Test/Example.qml"
        pin = {path: '''pragma Singleton
import QtQuick
Item {
    property int count: 0
    function current() { count++; }
    function read() { return count; }
}'''}
        floor = {path: '''pragma Singleton
import QtQuick
Item {
    id: root
    property int count: 0
    function retired() { count++; }
    function read() { return count; }
    function editor() { return { save: function() { root.count++; } }; }
}'''}
        services, returned = effect_tables(pin, supported_sources=(floor,))
        self.assertEqual(services, {"qs.Services.Test": {"Example": ["current", "retired"]}})
        self.assertEqual(returned, {"qs.Services.Test": {"Example": {"editor": ["save"]}}})

    def test_inventory_unions_supported_sources_without_replacing_effects(self):
        pure_singleton = "pragma Singleton\nimport QtQuick\nQtObject { function read() { return 1; } }"
        pin = {
            "Commons/Example.qml": pure_singleton,
            "Services/Test/Other.qml": pure_singleton,
            "Services/Test/Regular.qml": pure_singleton.removeprefix("pragma Singleton\n"),
        }
        floor = {"Services/Test/Retired.qml": pure_singleton}
        middle = {"Services/Test/Intermediate.qml": pure_singleton, "Services/Test/Other.qml": pure_singleton}
        services = {"qs.Services.Test": {"Other": ["put"]}}
        include_singleton_inventory(services, (pin, floor, middle))
        self.assertEqual(services, {
            "qs.Commons": {"Example": []},
            "qs.Services.Test": {"Other": ["put"], "Retired": [], "Intermediate": []},
        })

    def test_supported_releases_start_at_floor_and_use_only_matching_release_tags(self):
        tags = b"v0.10.0\nv0.9.3\nv0.9.2\nv0.9.3-rc1\nv0.9.1\nv99.1.0\n"
        git = Mock(side_effect=[b"false\n", tags, b"0.10.0\n", b"0.9.3\n", b"0.9.2\n", b"fork\n"])
        self.assertEqual(supported_release_refs(git, "pin", "0.9.2"), [
            "refs/tags/v0.9.2", "refs/tags/v0.9.3", "refs/tags/v0.10.0",
        ])
        self.assertEqual(git.call_args_list[1].args, ("tag", "--merged", "pin", "--list", "v*"))

    def test_incomplete_release_history_is_refused(self):
        with self.assertRaisesRegex(ValueError, "release tags"):
            supported_release_refs(Mock(return_value=b"true\n"), "pin", "0.14.0")
        with self.assertRaisesRegex(ValueError, "required Atmosphera release v0.14.0"):
            supported_release_refs(Mock(side_effect=[b"false\n", b"v0.13.0\n"]), "pin", "0.14.0")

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
