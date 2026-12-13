#!/usr/bin/env python3
"""VM-only unit tests for the static preview admission decisions."""

import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from preview_admission import (
    CALL_RESULT, ExecutionUnit, Inspector, QmlObject, Refused, declaration_key, handler_source,
    inspect_preview_tree, reflection_hazards, shell_singleton, source_tokens,
)


class PreviewAdmissionTests(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)

    def write(self, path, text):
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8")

    def inspect(self, generation="first", entry="Panel.qml", excluded=("Main.qml",)):
        result = inspect_preview_tree(self.root, entry, excluded, generation)
        self.assertEqual(result["generation"], generation)
        return result["admitted"], result["reason"], result["file"]

    def test_preview_receipt_lists_only_inspected_qml_sources(self):
        self.write("Panel.qml", 'import QtQuick\nimport "Helper.js" as Helper\nItem { Tile {} }')
        self.write("Tile.qml", "import QtQuick\nRectangle {}")
        self.write("Unused.qml", "import QtQuick\nRectangle {}")
        self.write("Helper.js", "function value() { return 42; }")
        result = inspect_preview_tree(self.root, "Panel.qml", [], "clean")
        self.assertTrue(result["admitted"], result)
        self.assertEqual(result["sources"], ["Panel.qml", "Tile.qml"])
        result = inspect_preview_tree(self.root, "Panel.qml", ["Tile.qml"], "refused")
        self.assertFalse(result["admitted"], result)
        self.assertNotIn("sources", result)

    def test_declaration_key_uses_one_based_utf16_column(self):
        text = "Item { Item {} /*🌱*/ Item {} }"
        tokens = source_tokens(text, "Panel.qml")
        self.assertEqual([declaration_key("Panel.qml", row[0] + 1, row.column) for row in tokens if row[1] == "Item"],
                         ["Panel.qml:1:1", "Panel.qml:1:8", "Panel.qml:1:23"])

    def test_reflection_hazards(self):
        for source, expected in (
            ('// Proxy, Object.defineProperty\n const note = "a Proxy"', False),
            ("const each = {get() {}, set(k) {}}; each.get()", False),
            ("const o = Object.create(other())", False),
            ("const o = Object.create(null, {name: {value: 1}})", True),
            ("const p = new Proxy({ amount: 5 }, {get(target, key) { return target[key] }})", True),
            ("const o = {get name() { return 3 }}", True),
            ("const o = {set [name](v) { return v }}", True),
            ("const o = { get 'name'() { return 3 }}", True),
            ("Object.defineProperty(o, name, d)", True),
            ("Object.defineProperties(o, props)", True),
            ("o.__defineGetter__(name, f)", True),
            ("o.__defineSetter__(name, f)", True),
            ("Object.setPrototypeOf(o, base)", True),
            ("o.__proto__ = base", True),
            ("const o = {[Symbol.toStringTag]: 'Array'}", True),
        ):
            with self.subTest(source=source):
                self.assertEqual(reflection_hazards(source_tokens(source, "Fixture.js")), expected)

    def test_function_effects_keep_declarations_and_imports_separate(self):
        self.write("Panel.qml", '''import QtQuick
import "Tools.js" as Tools
Item {
    property int a: 2; property int b: 3; property int count: 0
    function total() { return a + b }
    function bump() { count += 1 }
    function scaled(f) { return a * f }
    function stamp() { console.log(a) }
    function viaImport() { return Tools.twice() }
    function recursion() { return recursion() }
    Item { function total() { return 5 } } Item { property int count: 0; function total() { count += 1 } }
}''')
        self.write("Tools.js", "function twice() { let n = 2; ++n; return n * 2 }\n")
        result = inspect_preview_tree(self.root, "Panel.qml", [], "clean")
        self.assertTrue(result["admitted"], result)
        self.assertTrue(result["reflectionSafe"])
        self.assertEqual(result["functionEffects"], {
            "Panel.qml:3:1.total": "reads", "Panel.qml:3:1.bump": "changes",
            "Panel.qml:3:1.scaled": "reads", "Panel.qml:3:1.viaImport": "reads",
            "Panel.qml:11:5.total": "reads", "Panel.qml:11:44.total": "changes",
            "Tools.js.twice": "reads",
        })

    def test_imported_hazard_does_not_change_admission(self):
        self.write("Panel.qml", 'import QtQuick\nimport "InspectedData.js" as InspectedData\nItem {}')
        self.write("InspectedData.js", 'function wrap(x) { return new Proxy(x, {}) }')
        result = inspect_preview_tree(self.root, "Panel.qml", [], "clean")
        self.assertTrue(result["admitted"], result)
        self.assertEqual(result["sources"], ["Panel.qml"])
        self.assertEqual(result["inspectionScripts"], ["InspectedData.js"])
        self.assertFalse(result["reflectionSafe"])

    def test_effect_scope_does_not_hide_a_write_to_outer_state(self):
        self.write("Panel.qml", '''import QtQuick
Item {
    property int count: 0
    function increment() { if (true) { let count = 0; ++count }; ++count }
    function nested() { if (true) { let num = 0; ++num } return 1 }
    function fromWriter() { return increment() }
    function fromReader() { return nested() }
    function afterNewline() {
        let local = 0
        local
        ++count
    }
}''')
        result = inspect_preview_tree(self.root, "Panel.qml", [], "clean")
        self.assertEqual(result["functionEffects"], {
            "Panel.qml:2:1.increment": "changes", "Panel.qml:2:1.nested": "reads",
            "Panel.qml:2:1.fromWriter": "changes", "Panel.qml:2:1.fromReader": "reads",
            "Panel.qml:2:1.afterNewline": "changes",
        })

    def test_reader_proof_does_not_assume_local_types_or_stable_exports(self):
        self.write("Panel.qml", '''import QtQuick
import "Tools.js" as Tools
Item {
    property var value
    function changedLocal() { let n = 1; n = value; return n + 2 }
    function shadowedLocal() { let n = 1; { let n = value; return n + 2 } }
    function groupedCall() { return ("text")() }
    function unstableImport() { return Tools.later() }
    function prefix() { return 1 + 2 }
}''')
        self.write("Tools.js", "function later() { return 3 }; later = function() { return 4 }")
        result = inspect_preview_tree(self.root, "Panel.qml", [], "local-proof")
        self.assertTrue(result["admitted"], result)
        self.assertEqual(result["functionEffects"], {"Panel.qml:3:1.prefix": "reads"})

    def test_declaration_columns_match_editor_text_with_bom_and_crlf(self):
        self.write("Panel.qml", '\ufeffimport QtQuick as Q\r\nQ.Item { /*🌱*/ component Nested: Q.Item { function value() { return 2 } } }')
        result = inspect_preview_tree(self.root, "Panel.qml", [], "marker-proof")
        self.assertTrue(result["admitted"], result)
        self.assertEqual(result["functionEffects"], {"Panel.qml:2:35.value": "reads"})

    def test_native_effect_requires_a_proven_receiver(self):
        self.write("Panel.qml", '''import QtQuick as Q
Q.Item {
    property var other
    Q.Timer { id: clock }
    function changesTimer() { clock.restart() }
    function changesItem() { forceActiveFocus() }
    function unknown() { other.restart() }
    function throughMethod() { return changesTimer() }
}''')
        result = inspect_preview_tree(self.root, "Panel.qml", [], "native-effects")
        self.assertTrue(result["admitted"], result)
        self.assertEqual(result["functionEffects"], {
            "Panel.qml:2:1.changesTimer": "changes", "Panel.qml:2:1.changesItem": "changes",
            "Panel.qml:2:1.throughMethod": "changes",
        })

    def test_exposed_script_namespace_is_not_a_reader_source(self):
        self.write("Panel.qml", '''import QtQuick
import "Tools.js" as Tools
Item {
    property var helpers: Tools
    function read() { return Tools.value() }
}''')
        self.write("Tools.js", "function value() { return 42 }")
        result = inspect_preview_tree(self.root, "Panel.qml", [], "exposed-script")
        self.assertTrue(result["admitted"], result)
        self.assertEqual(result["functionEffects"], {})

    def test_method_proof_failure_is_additive(self):
        self.write("Panel.qml", "import QtQuick\nItem { function read() { return 1 } }")
        with patch("preview_admission.function_sites", side_effect=ValueError("unsupported proof")):
            result = inspect_preview_tree(self.root, "Panel.qml", [], "unsupported")
        self.assertEqual(result, {"generation": "unsupported", "admitted": True, "reason": "", "file": "",
                                  "sources": ["Panel.qml"], "inspectionScripts": [], "functionEffects": {}, "reflectionSafe": True})

    def test_calculator_bar_and_panel_preview_with_published_sources(self):
        self.root = Path(__file__).resolve().parents[2] / "noctalia-calculator"
        entries = json.loads((self.root / "manifest.json").read_text(encoding="utf-8"))["entryPoints"]
        roles = {"barWidget", "panel", "desktopWidget", "controlCenterWidget"}
        excluded = [entry for role, entry in entries.items() if role not in roles]
        for role in ("barWidget", "panel"):
            with self.subTest(role=role):
                self.assertEqual(self.inspect(entry=entries[role], excluded=excluded), (True, "", ""))

    def test_daily_quote_remains_refused_for_placement_settings_write(self):
        self.root = Path(__file__).resolve().parents[2] / "daily-quote"
        entries = json.loads((self.root / "manifest.json").read_text(encoding="utf-8"))["entryPoints"]
        entry = entries["desktopWidget"]
        excluded = [path for path in entries.values() if path != entry]
        self.assertEqual(self.inspect(entry=entry, excluded=excluded), (False, "shell-write", entry))

    def test_service_editor_calls_require_a_known_writing_member(self):
        for operation, admitted in (
            ('UI.DesktopWidgetRegistry.createWidgetSettingsEditor("screen", 0).submit({})', False),
            ('const editor = UI.DesktopWidgetRegistry.createWidgetSettingsEditor("screen", 0); editor["submit"]({})', False),
            ('const editor = UI.DesktopWidgetRegistry.createWidgetSettingsEditor("screen", 0); const submit = editor.submit; submit({})', False),
            ('const editor = UI.DesktopWidgetRegistry.createWidgetSettingsEditor("screen", 0); return editor.initialValue', True),
            ('const editor = {submit: () => 1}; editor.submit()', True),
        ):
            with self.subTest(operation=operation):
                self.write("Panel.qml", f'''import QtQuick
                    import qs.Services.UI as UI
                    Item {{ function action() {{ {operation}; }} }}''')
                expected = (True, "", "") if admitted else (False, "shell-write", "Panel.qml")
                self.assertEqual(self.inspect(), expected)

    def test_call_scan_classifies_each_invoked_receiver(self):
        def fixture_effect(module, name, members):
            return (module, name, tuple(members)) == ("Example", "Demo", ("value", CALL_RESULT, "change"))

        for expression, expected in (
            ("(Example.Demo.value()).change()", (False, "shell-write", "Panel.qml")),
            ("Example.Demo.value().change()?.result", (False, "shell-write", "Panel.qml")),
            ("(Example.Demo.value()).read()", (True, "", "")),
            ("replace(Example.Demo.value()).change()", (True, "", "")),
        ):
            with self.subTest(expression=expression), patch("preview_admission.returned_mutator", side_effect=fixture_effect):
                self.write("Panel.qml", f"import QtQuick\nimport Example as Example\nItem {{ function action() {{ return {expression}; }} }}")
                self.assertEqual(self.inspect(), expected)

    def test_invocation_classification_uses_the_receivers_at_evaluation_time(self):
        def fixture_mutator(module, name, members):
            return (module, name, tuple(members)) == ("Example", "Demo", ("change",))

        for body, admitted in (
            ("(Example.Demo).change();", False),
            ("(Example.Demo).read();", True),
            ("let receiver = Example.Demo; receiver = receiver.change();", False),
            ("let receiver = Example.Demo; receiver = {}; receiver.change();", True),
        ):
            for route, allow_input in (
                (f"function action() {{ {body} }}", False),
                (f"MouseArea {{ onClicked: {{ {body} }} }}", True),
            ):
                with self.subTest(route=route), patch("preview_admission.shell_mutator", side_effect=fixture_mutator), \
                        patch("preview_admission.shell_singleton", side_effect=lambda m, n: (m, n) == ("Example", "Demo")):
                    self.write("Panel.qml", f"import QtQuick\nimport Example as Example\nItem {{ {route} }}")
                    expected = (True, "", "") if admitted or allow_input else (False, "shell-write", "Panel.qml")
                    self.assertEqual(self.inspect(), expected)

    def test_shell_reads_include_aliased_bindings_comparisons_and_getters(self):
        self.write("Panel.qml", '''import QtQuick
            import qs.Commons as Common
            import qs.Services.UI
            Item {
                property var bar: Common.Settings.data.bar
                property bool onTop: bar.position === "top"
                property var serviceValue: PanelService.isPanelOpen("clock")
                Component.onCompleted: { const snapshot = {...bar}; snapshot.position = "left"; }
            }''')
        self.assertEqual(self.inspect(), (True, "", ""))

    def test_shell_service_method_effects(self):
        cases = (
            ("PowerProfileService.cycleProfile()", False),
            ("const service = Power.PowerProfileService; service['cycleProfile']()", False),
            ("const key = 'cycleProfile'; const cycle = Power['PowerProfileService'][key]; cycle()", False),
            ("CompositorService.cycleKeyboardLayout()", False),
            ("InputMethodService.switchTo('example')", False),
            ("PowerProfileService.isDefault()", True),
            ("const key = 'getName'; const service = Power.PowerProfileService; service[key]()", True),
            ("const local = { cycleProfile: () => 1 }; local.cycleProfile()", True),
        )
        for operation, admitted in cases:
            with self.subTest(operation=operation):
                self.write("Panel.qml", f'''import QtQuick
                    import qs.Services.Power
                    import qs.Services.Power as Power
                    import qs.Services.Compositor
                    import qs.Services.Keyboard
                    Item {{ function action() {{ {operation}; }} }}''')
                expected = (True, "", "") if admitted else (False, "shell-write", "Panel.qml")
                self.assertEqual(self.inspect(), expected)

    def test_shell_writes_include_direct_assignments_and_collection_mutations(self):
        for operation in ('Settings.data.bar.position = "top"', 'Settings.data.bar.count++',
                          'const bars = Settings.data.bar; bars.widgets.push({})',
                          'PanelService["closePanel"]("clock")'):
            with self.subTest(operation=operation):
                self.write("Panel.qml", f"import QtQuick\nItem {{ Component.onCompleted: {{ {operation}; }} }}")
                self.assertEqual(self.inspect(), (False, "shell-write", "Panel.qml"))

    def test_wallpaper_sources_writes_require_input(self):
        for member, admitted in (
            ('Component.onCompleted: UI.WallpaperSources.selectSource("fixture")', False),
            ('Component.onCompleted: (UI.WallpaperSources).setFavorite("fixture", false)', False),
            ('MouseArea { onClicked: UI.WallpaperSources.selectSource("fixture") }', True),
            ('property var source: UI.WallpaperSources.sourceForKey("fixture")', True),
        ):
            with self.subTest(member=member):
                self.write("Panel.qml", f"import QtQuick\nimport qs.Services.UI as UI\nItem {{ {member} }}")
                expected = (True, "", "") if admitted else (False, "shell-write", "Panel.qml")
                self.assertEqual(self.inspect(), expected)

    def test_generated_singleton_inventory_includes_empty_rows_and_respects_module(self):
        table = {"services": {"qs.Services.Example": {"ExampleSingleton": []}}}
        with patch("preview_admission.service_effects_table", return_value=table):
            self.assertTrue(shell_singleton("qs.Services.Example", "ExampleSingleton"))
            self.assertTrue(shell_singleton("", "ExampleSingleton"))
            self.assertFalse(shell_singleton("qs.Services.UI", "ExampleSingleton"))
            self.assertFalse(shell_singleton("qs.Commons", "Settings"))

    def test_released_wallpaper_singleton_writes_remain_refused(self):
        for operation in (
            'UI.WallpaperProviderRegistry.registerPool("fixture", {})',
            'UI.WallhavenService.lastError = "fixture"',
        ):
            with self.subTest(operation=operation):
                self.write("Panel.qml", "import QtQuick\nimport qs.Services.UI as UI\n"
                           f"Item {{ Component.onCompleted: {{ {operation}; }} }}")
                self.assertEqual(self.inspect(), (False, "shell-write", "Panel.qml"))

    def test_only_shell_writes_reachable_without_input_refuse(self):
        operation = 'Settings.data.bar.count++'
        for member, admitted in (
            (f'MouseArea {{ onClicked: {{ {operation} }} }}', True),
            (f'TapHandler {{ onTapped: () => {{ {operation} }} }}', True),
            (f'Controls.Button {{ onPressed: {{ {operation} }} }}', True),
            (f'TextInput {{ onAccepted: {{ {operation} }} }}', True),
            (f'Keys.onSpacePressed: {{ {operation} }}', True),
            (f'Component.onCompleted: {{ {operation} }}', False),
            (f'Loader {{ onLoaded: {{ {operation} }} }}', False),
            (f'property int count: {operation}', False),
            (f'width: {{ {operation}; return 42 }}', False),
            (f'Timer {{ onTriggered: {{ {operation} }} }}', False),
            (f'onWidthChanged: {{ {operation} }}', False),
            (f'Connections {{ target: Settings; function onClicked() {{ {operation} }} }}', False),
            (f'Connections {{ target: Settings; onClicked: {{ {operation} }} }}', False),
            (f'signal clicked(); onClicked: {{ {operation} }}', False),
        ):
            with self.subTest(member=member):
                self.write("Panel.qml", f'import QtQuick\nimport QtQuick.Controls as Controls\n'
                           f'import qs.Commons\nItem {{ {member} }}')
                expected = (True, "", "") if admitted else (False, "shell-write", "Panel.qml")
                self.assertEqual(self.inspect(), expected)

    def test_shell_write_reachability_follows_helpers_and_programmatic_signal_emission(self):
        for extra, admitted in (
            ('', True),
            ('Component.onCompleted: run()', False),
            ('Loader { onLoaded: root.run() }', False),
            ('Timer { onTriggered: root["run"]() }', False),
            ('property int load: root.run()', False),
            ('Component.onCompleted: Qt.callLater(root.run)', False),
            ('Component.onCompleted: root[dynamicMethod]()', False),
            ('Component.onCompleted: button.click()', False),
            ('Component.onCompleted: button.clicked()', False),
        ):
            with self.subTest(extra=extra):
                self.write("Panel.qml", f'''import QtQuick
                    import QtQuick.Controls
                    import qs.Commons
                    Item {{
                        id: root
                        function run() {{ commitChange() }}
                        function commitChange() {{ Settings.save() }}
                        Button {{ id: button; onClicked: root.run() }}
                        {extra}
                    }}''')
                expected = (True, "", "") if admitted else (False, "shell-write", "Panel.qml")
                self.assertEqual(self.inspect(), expected)

    def test_native_activation_links_all_signals_on_the_receiver(self):
        for module, control, handler, activator in (
            ('QtQuick.Controls', 'Button', 'onPressed', 'click'),
            ('QtQuick.Controls', 'Button', 'onReleased', 'animateClick'),
            ('QtQuick.Controls', 'CheckBox', 'onToggled', 'click'),
            ('QtQuick.Controls', 'MenuItem', 'onTriggered', 'animateClick'),
            ('QtQuick.Controls', 'Action', 'onTriggered', 'trigger'),
        ):
            with self.subTest(control=control, handler=handler, activator=activator):
                source = QmlObject((module, control, ()), frozenset(), ())
                kind, keys = handler_source((handler,), source, None)
                self.assertEqual(kind, 'input')
                self.assertIn((source, activator), keys)
                self.assertEqual(source.trigger_keys(activator), ((source, activator),))
                other = QmlObject((module, control, ()), frozenset(), ())
                self.assertTrue(set(other.trigger_keys(activator)).isdisjoint(keys))
        mouse = QmlObject(('QtQuick', 'MouseArea', ()), frozenset(), ())
        self.assertEqual(mouse.trigger_keys('click'), ())

    def test_shell_write_reachability_crosses_local_qml_and_js_files(self):
        self.write("Card.qml", '''import QtQuick
            import "Write.js" as Write
            Item { function run() { Write.save() } }''')
        self.write("Write.js", 'function save() { Settings.save() }')
        for trigger, expected in (
            ('MouseArea { onClicked: card.run() }', (True, "", "")),
            ('Component.onCompleted: card.run()', (False, "shell-write", "Write.js")),
        ):
            with self.subTest(trigger=trigger):
                self.write("Panel.qml", f'import QtQuick\nItem {{ Card {{ id: card }} {trigger} }}')
                self.assertEqual(self.inspect(), expected)

    def test_local_signal_forwarding_keeps_the_original_trigger(self):
        self.write("controls/BarPill.qml", '''import QtQuick
            Item {
                id: pill
                signal clicked
                signal forward
                onForward: pill.clicked()
                MouseArea { onClicked: pill.forward() }
            }''')
        for extra, root in (
            ('Item { id: unrelated; signal forward; Component.onCompleted: unrelated.forward() }', None),
            ('Component.onCompleted: relay.forward()', 'Component.onCompleted'),
            ('Timer { onTriggered: { const key = "forward"; const emitSignal = relay[key]; emitSignal() } }', 'onTriggered'),
            ('Component.onCompleted: relay[dynamicSignal]()', 'Component.onCompleted'),
        ):
            with self.subTest(extra=extra):
                self.write("Panel.qml", f'''import QtQuick
                    import "controls" as Local
                    Item {{
                        Local.BarPill {{ id: relay; onClicked: Settings.save() }}
                        property int cursorDecision: relay.clicked ? 1 : 0
                        {extra}
                    }}''')
                if root is None:
                    self.assertEqual(self.inspect(), (True, "", ""))
                else:
                    inspector = Inspector(self.root, ())
                    inspector.inspect_file(self.root / "Panel.qml")
                    with self.assertRaises(Refused) as failure:
                        inspector.reachability.check()
                    self.assertEqual(failure.exception.reason, "shell-write")
                    self.assertEqual(failure.exception.root.name, root)

    def test_local_name_collision_does_not_supply_an_input_root(self):
        self.write("BarPill.qml", '''import QtQuick
            Item {
                id: pill
                signal clicked
                signal forward
                onForward: pill.clicked()
                Timer { onTriggered: pill.forward() }
            }''')
        self.write("Panel.qml", '''import QtQuick
            import qs.Modules.Bar.Extras
            Item { BarPill { onClicked: Settings.save() } }''')
        inspector = Inspector(self.root, ())
        inspector.inspect_file(self.root / "Panel.qml")
        with self.assertRaises(Refused) as failure:
            inspector.reachability.check()
        self.assertEqual(failure.exception.root.name, "onTriggered")
        self.assertEqual(failure.exception.root.file, "BarPill.qml")

    def test_opaque_input_does_not_prove_a_forwarded_signal(self):
        self.write("Panel.qml", '''import QtQuick
            Item {
                Item { signal clicked; onClicked: Settings.save() }
                MouseArea { onClicked: receiver[method]() }
            }''')
        self.assertEqual(self.inspect(), (False, "shell-write", "Panel.qml"))

    def test_window_refusal_does_not_depend_on_input(self):
        script, reason = 'Qt.createQmlObject("import QtQuick; Window {}", parent)', 'window'
        self.write("Panel.qml", f'import QtQuick\nimport Quickshell\n'
                   f'MouseArea {{ onClicked: {{ {script} }} }}')
        self.assertEqual(self.inspect(), (False, reason, "Panel.qml"))

    def test_detached_start_requires_input(self):
        script = 'Quickshell.execDetached(["example"])'
        self.write("Panel.qml", f'import QtQuick\nimport Quickshell\n'
                   f'MouseArea {{ onClicked: {{ {script} }} }}')
        self.assertEqual(self.inspect(), (True, "", ""))
        self.write("Panel.qml", f'import QtQuick\nimport Quickshell\n'
                   f'Item {{ property var result: {script} }}')
        self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_comments_and_ordinary_text_are_not_code(self):
        self.write("Panel.qml", '''import QtQuick
            // import Unexpected
            Item { /* Window {} */ property string title: "Process, execDetached, Settings" }
        ''')
        self.assertEqual(self.inspect(), (True, "", ""))

    def test_dormant_process_is_admitted(self):
        source = "import QtQuick\nimport Quickshell.Io as IO\nItem {\nproperty var pluginApi\nIO.Process { running: false }\n}"
        self.write("Panel.qml", source)
        self.assertEqual(self.inspect(), (True, "", ""))
        for running in ("true", "parent.enabled"):
            with self.subTest(running=running):
                self.write("Panel.qml", source.replace("running: false", f"running: {running}"))
                self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_process_start_reachability_follows_assignments_and_helpers(self):
        for trigger, expected in (
            ("MouseArea { onClicked: run() }", (True, "", "")),
            ("Timer { onTriggered: run() }", (False, "process", "Panel.qml")),
            ("Component.onCompleted: run()", (False, "process", "Panel.qml")),
            ("Loader { onLoaded: run() }", (False, "process", "Panel.qml")),
        ):
            with self.subTest(trigger=trigger):
                self.write("Panel.qml", f'''import QtQuick
                    import Quickshell.Io as IO
                    Item {{
                        IO.Process {{ id: job }}
                        function run() {{ job.running = true }}
                        {trigger}
                    }}''')
                self.assertEqual(self.inspect(), expected)

    def test_process_methods_follow_input_and_certify_the_helper_as_changes(self):
        for invocation in ('job.exec(["example"])', 'job.startDetached()',
                           '(job)["exec"](["example"])', 'exec(["example"])',
                           'const f = job.exec; f.call(job, ["example"])'):
            with self.subTest(invocation=invocation):
                source = f'''import QtQuick
                    import Quickshell.Io
                    MouseArea {{
                        Process {{
                            id: job
                            function run() {{ {invocation} }}
                        }}
                        onClicked: job.run()
                    }}'''
                self.write("Panel.qml", source)
                result = inspect_preview_tree(self.root, "Panel.qml", [], 1)
                self.assertTrue(result["admitted"], result)
                self.assertEqual(list(result["functionEffects"].values()), ["changes"])
                self.write("Panel.qml", source.replace("onClicked:", "Component.onCompleted:"))
                self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_process_wrapper_and_typed_member_follow_input(self):
        self.write("Worker.qml", '''import QtQuick
            import Quickshell.Io
            Process { function start() { running = true } }''')
        source = '''import QtQuick
            MouseArea {
                id: root
                component InlineWorker: Worker {}
                property InlineWorker worker: InlineWorker {}
                onClicked: root.worker.start()
            }'''
        self.write("Panel.qml", source)
        self.assertEqual(self.inspect(), (True, "", ""))
        self.write("Panel.qml", source.replace("onClicked:", "Component.onCompleted:"))
        self.assertEqual(self.inspect(), (False, "process", "Worker.qml"))

    def test_process_aliases_and_lexical_receivers(self):
        for body in ('const target = root.worker; (target)["running"] = enabled',
                     'const target = root.indirect; target.exec(["example"])',
                     'const target = worker; target.exec(["example"])',
                     'root.busy = enabled'):
            with self.subTest(body=body):
                source = f'''import QtQuick
                    import Quickshell.Io as IO
                    MouseArea {{
                        id: root
                        property alias worker: job
                        property alias busy: job.running
                        property var indirect: worker
                        IO.Process {{ id: job }}
                        onClicked: {{ {body} }}
                    }}'''
                self.write("Panel.qml", source)
                self.assertEqual(self.inspect(), (True, "", ""))
                self.write("Panel.qml", source.replace("onClicked:", "Component.onCompleted:"))
                self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_running_binding_and_property_changes_targets(self):
        for host in ('Binding { target: job; property: "running"; value: VALUE }',
                     'Binding { job.running: VALUE }',
                     'State { PropertyChanges { target: job; running: VALUE } }',
                     'State { PropertyChanges { job { running: VALUE } } }',
                     'State { PropertyChanges { job.running: VALUE } }'):
            for value, expected in (("false", (True, "", "")), ("parent.enabled", (False, "process", "Panel.qml"))):
                with self.subTest(host=host, value=value):
                    self.write("Panel.qml", f'''import QtQuick
                        import Quickshell.Io
                        Item {{ Process {{ id: job }} {host.replace('VALUE', value)} }}''')
                    self.assertEqual(self.inspect(), expected)

        self.write("Panel.qml", '''import QtQuick
            import Quickshell.Io
            Process { Binding on running { value: command.length > 0 } }''')
        self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_process_stop_read_and_non_process_calls_do_not_start_one(self):
        self.write("Panel.qml", '''import QtQuick
            import Quickshell.Io
            Item {
                Timer { id: timer; running: true }
                QtObject { id: other; function exec() { return 1 } }
                Process { id: job; property bool observed: running }
                Component.onCompleted: {
                    timer.start()
                    other.exec()
                    job.running = (false)
                    job.signal(15)
                    job.write("text")
                }
            }''')
        self.assertEqual(self.inspect(), (True, "", ""))

    def test_unresolved_process_receiver_keeps_the_veto_even_from_input(self):
        self.write("Panel.qml", '''import QtQuick
            import Quickshell.Io
            MouseArea {
                Process { id: job }
                property string operation: "exec"
                onClicked: job[operation](["example"])
            }''')
        self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_written_qml_member_no_longer_has_initializer_only_evidence(self):
        for receiver in ("selected", "root.selected"):
            with self.subTest(receiver=receiver):
                self.write("Panel.qml", f'''import QtQuick
                    import Quickshell.Io
                    Item {{
                        id: root
                        property var selected: null
                        Process {{}}
                        Component.onCompleted: {{ refreshReceiver(); root.selected?.exec() }}
                        function refreshReceiver() {{ {receiver} = null }}
                    }}''')
                self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_written_callable_keeps_process_start_evidence(self):
        for suffix in ((), ("call",), ("apply",)):
            with self.subTest(suffix=suffix):
                inspector = Inspector(self.root, ())
                job = QmlObject(("Quickshell.Io", "Process", ()), frozenset(), (), process_type=True)
                owner = QmlObject(("QtQuick", "Item", ()), frozenset(), (),
                                  process_fields={"action": {(job, "exec")}}, mutable_fields={"action"})
                unit = ExecutionUnit("Panel.qml", 1, "startup", "automatic")
                inspector.reachability.units.append(unit)
                inspector.reachability.has_process = True
                inspector.note_process_member((owner, "action", *suffix), "call", None, unit)
                inspector.note_process_member((owner, "action"), "write", None, unit, mutates=True)
                inspector.finish_process_members()
                with self.assertRaises(Refused) as refusal:
                    inspector.reachability.check()
                self.assertEqual(refusal.exception.reason, "process")

    def test_unresolved_written_callable_can_start_a_process_without_input(self):
        for invocation in ("root.action()", "root.action.call(null)", "root.action.apply(null, [])"):
            for process, handler, expected in (
                ("Process {}", "Component.onCompleted", (False, "process", "Panel.qml")),
                ("Process {}", "onClicked", (True, "", "")),
                ("", "Component.onCompleted", (True, "", "")),
            ):
                with self.subTest(invocation=invocation, process=process, handler=handler):
                    self.write("Panel.qml", f'''import QtQuick
                        import Quickshell.Io
                        MouseArea {{
                            id: root
                            property var action: null
                            {process}
                            {handler}: {{ root.action = () => 42; {invocation} }}
                        }}''')
                    self.assertEqual(self.inspect(), expected)

    def test_written_receiver_keeps_detached_start_evidence_without_process_type(self):
        inspector = Inspector(self.root, ())
        owner = QmlObject(("QtQuick", "Item", ()), frozenset(), (),
                          process_fields={"launcher": {("Quickshell",)}}, mutable_fields={"launcher"})
        unit = ExecutionUnit("Panel.qml", 1, "startup", "automatic")
        inspector.reachability.units.append(unit)

        def resolve(ref):
            return "Quickshell", ref[0], ref[1:]

        inspector.note_process_member((owner, "launcher", "execDetached"), "call", resolve, unit)
        inspector.note_process_member((owner, "launcher"), "write", resolve, unit, mutates=True)
        inspector.finish_process_members()
        with self.assertRaises(Refused) as refusal:
            inspector.reachability.check()
        self.assertEqual(refusal.exception.reason, "process")

    def test_reflective_writes_to_process_are_refused(self):
        for write in ('Object.assign(job, {running: true})', 'Reflect.set(job, "running", true)'):
            with self.subTest(write=write):
                self.write("Panel.qml", f'''import QtQuick
                    import Quickshell.Io
                    Item {{ Process {{ id: job }} Component.onCompleted: {{ {write} }} }}''')
                self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_loader_initial_properties_are_checked_on_loaded_process(self):
        self.write("Worker.qml", "import Quickshell.Io\nProcess {}")
        for extra, expected in (("", (True, "", "")),
                                (", {running: false}", (True, "", "")),
                                (", {running: true}", (False, "process", "Panel.qml"))):
            with self.subTest(extra=extra):
                self.write("Panel.qml", f'''import QtQuick
                    Loader {{ id: loader; Component.onCompleted: loader.setSource("Worker.qml"{extra}) }}''')
                self.assertEqual(self.inspect(), expected)

    def test_computed_member_on_unknown_receiver_keeps_the_process_veto(self):
        self.write("Panel.qml", '''import QtQuick
            import Quickshell.Io
            Item {
                Process {}
                function observe(receiver, key) { receiver[key]() }
                Component.onCompleted: observe(Qt, "application")
            }''')
        self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_loaded_process_hook_is_an_automatic_root_even_when_creation_is_click_only(self):
        self.write("Panel.qml", '''import QtQuick
            MouseArea {
                Loader { id: contents }
                onClicked: contents.setSource("Worker.qml")
            }''')
        self.write("Worker.qml", '''import QtQuick
            import Quickshell.Io
            Process { Component.onCompleted: exec(["example"]) }''')
        self.assertEqual(self.inspect(), (False, "process", "Worker.qml"))

    def test_dynamic_process_instance_keeps_the_veto(self):
        self.write("Worker.qml", "import Quickshell.Io\nProcess {}")
        for factory in ('Qt.createQmlObject("import Quickshell.Io; Process {}", parent)',
                        'Qt.createComponent("Worker.qml").createObject(parent)'):
            with self.subTest(factory=factory):
                self.write("Panel.qml", f'import QtQuick\nMouseArea {{ onClicked: {{ {factory} }} }}')
                self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_automatic_process_reason_has_precedence_over_shell_write(self):
        self.write("Panel.qml", '''import QtQuick
            import Quickshell
            import qs.Commons
            Item {
                Component.onCompleted: Settings.data.foo = true
                property var startResult: Quickshell.execDetached(["example"])
            }''')
        self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_screenshot_bar_preview_with_published_sources(self):
        self.root = Path(__file__).resolve().parents[2] / "screenshot"
        entries = json.loads((self.root / "manifest.json").read_text(encoding="utf-8"))["entryPoints"]
        entry = entries["barWidget"]
        result = inspect_preview_tree(self.root, entry, [path for path in entries.values() if path != entry], "screenshot")
        self.assertTrue(result["admitted"], result)
        self.assertIn("ScreenshotHelper.qml", result["sources"])

    def test_detached_process_reference_is_not_a_start(self):
        source = "import QtQuick\nimport Quickshell as QS\nItem { property var start: QS.Quickshell.execDetached }"
        self.write("Panel.qml", source)
        self.assertEqual(self.inspect(), (True, "", ""))
        self.write("Panel.qml", source.replace("execDetached", 'execDetached(["example"])'))
        self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_literal_index_on_quickshell_is_a_process_reference(self):
        source = '''import QtQuick
            import Quickshell as QS
            Item { property var run: QS.Quickshell["execDetached"] }'''
        self.write("Panel.qml", source)
        self.assertEqual(self.inspect(), (True, "", ""))
        self.write("Panel.qml", source.replace('["execDetached"]', '["execDetached"](["example"])'))
        self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_process_member_inside_template_uses_alias_and_constant_index(self):
        source = '''import QtQuick
            import Quickshell as QS
            Item { function run() {
                const key = "execDetached";
                const runner = QS.Quickshell;
                return `plain Settings ${runner?.[key]}`;
            } }'''
        self.write("Panel.qml", source)
        self.assertEqual(self.inspect(), (True, "", ""))
        self.write("Panel.qml", source.replace('runner?.[key]', 'runner?.[key](["example"])'))
        self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_clock_template_interpolations_do_not_create_opaque_call_edges(self):
        source = '''import QtQuick
            import Quickshell
            import qs.Commons
            MouseArea {
                onEntered: {
                    const startFormatted = I18n.locale.toString(start, timeFormat);
                    const endFormatted = I18n.locale.toString(end, timeFormat);
                    return [`${startFormatted}-${endFormatted} ${event.summary}`];
                }
                onClicked: EFFECT
            }'''
        for effect, reason in (('Quickshell.execDetached(["example"])', "process"),
                               ("Settings.save()", "shell-write")):
            with self.subTest(reason=reason):
                fixture = source.replace("EFFECT", effect)
                self.write("Panel.qml", fixture)
                self.assertEqual(self.inspect(), (True, "", ""))
                self.write("Panel.qml", fixture.replace(
                    "${startFormatted}-${endFormatted}", "${(startFormatted)(endFormatted)}"))
                self.assertEqual(self.inspect(), (False, reason, "Panel.qml"))

    def test_window_and_process_names_in_unrelated_aliases_are_not_effects(self):
        self.write("Panel.qml", '''import QtQuick
            import Other.Module as E
            Item { E.Window {} E.Process {} property var helper: E.Quickshell.execDetached }''')
        self.assertEqual(self.inspect(), (True, "", ""))

    def test_local_exec_detached_name_does_not_run_a_process(self):
        self.write("Panel.qml", '''import QtQuick
            Item { function execDetached() { return 4; } property int xValue: execDetached() }''')
        self.assertEqual(self.inspect(), (True, "", ""))

    def test_window_is_refused_through_aliased_base(self):
        self.write("Panel.qml", 'import "pieces" as P\nP.Card {}')
        self.write("pieces/qmldir", "Card 1.0 Base.qml\n")
        self.write("pieces/Base.qml", "import QtQuick.Window as W\nW.Window {}")
        self.assertEqual(self.inspect(), (False, "window", "pieces/Base.qml"))

    def test_item_popup_is_not_a_window_but_window_popup_is(self):
        for mode, verdict in (("Item", (True, "", "")), ("Window", (False, "window", "Panel.qml"))):
            with self.subTest(mode=mode):
                self.write("Panel.qml", f'''import QtQuick
                    import QtQuick.Controls as C
                    Item {{ C.Popup {{ popupType: C.Popup.{mode} }} }}''')
                self.assertEqual(self.inspect(), verdict)

    def test_core_write_is_refused_through_transitive_js(self):
        self.write("Panel.qml", 'import QtQuick\nimport "helpers.js" as Helpers\nItem {}')
        self.write("helpers.js", '.pragma library\n.import "util/Write.js" as Write\n')
        self.write("util/Write.js", "function save() { const settings = Settings.data; settings.panel = {}; }")
        self.assertEqual(self.inspect(), (False, "shell-write", "util/Write.js"))

    def test_shell_write_hosts_and_operations(self):
        for body in ('Binding { target: Common.Settings.data; property: "bar"; value: ({}) }',
                     'PropertyChanges { target: Common.Settings.data; bar: ({}) }',
                     'Component.onCompleted: delete Common.Settings.data.bar',
                     'Component.onCompleted: ++Common.Settings.data.count',
                     'Component.onCompleted: Common.Settings.data.count += 1',
                     'Component.onCompleted: Object.assign(Common.Settings.data, {})'):
            with self.subTest(body=body):
                self.write("Panel.qml", f"import QtQuick\nimport qs.Commons as Common\nItem {{ {body} }}")
                self.assertEqual(self.inspect(), (False, "shell-write", "Panel.qml"))

    def test_review_receiver_reassignment(self):
        cases = (
            ('let target = {}; { target = Common.Settings.data; } target.mark = 1', False),
            ('let target = Common.Settings.data; { target = {}; } target.mark = 1', True),
            ('let target = {}; { let target = Common.Settings.data; } target.mark = 1', True),
            ('let target = Common.Settings.data; if (flag) { target = {}; } target.mark = 1', False),
            ('let target = Common.Settings.data; const neverCalled = () => { target = {}; }; target.mark = 1', False),
        )
        for body, admitted in cases:
            with self.subTest(body=body):
                self.write("Panel.qml", f"import QtQuick\nimport qs.Commons as Common\nItem {{ Component.onCompleted: {{ {body}; }} }}")
                self.assertEqual(self.inspect(), (True, "", "") if admitted else (False, "shell-write", "Panel.qml"))

    def test_review_grouped_target(self):
        for body in ('Binding { target: ((Common.Settings.data)); property: "mark"; value: 1 }',
                     'Component.onCompleted: Object.assign((Common.Settings.data), {mark: 1})',
                     'Component.onCompleted: Reflect.set(((Common.Settings.data)), "mark", 1)'):
            with self.subTest(body=body):
                self.write("Panel.qml", f"import QtQuick\nimport qs.Commons as Common\nItem {{ {body} }}")
                self.assertEqual(self.inspect(), (False, "shell-write", "Panel.qml"))

    def test_review_loader_id_scope(self):
        self.write("Card.qml", "import QtQuick\nItem {}")
        cases = (
            ('Loader { id: card } Component.onCompleted: card.setSource("Gone.qml")', False),
            ('Item { Component.onCompleted: card.source = "Gone.qml" } Loader { id: card }', False),
            ('Component { Item { Loader { id: card } } } Item { id: card; function setSource(name) {} } Component.onCompleted: card.setSource("Gone.qml")', True),
            ('component Shelf: Item { Loader { id: card } } Item { id: card; function setSource(name) {} } Component.onCompleted: card.setSource("Gone.qml")', True),
            ('Loader { id: card } component Shelf: Item { Item { id: card; function setSource(name) {} } Component.onCompleted: card.setSource("Gone.qml") }', True),
            ('Loader { id: card } Component { Item { Component.onCompleted: card.setSource("Gone.qml") } }', False),
            ('Loader { id: card } Component.onCompleted: { const card = {setSource: function(name) {}}; card.setSource("Gone.qml"); }', True),
            ('Loader { id: card } Component.onCompleted: card.setSource("Card.qml")', True),
        )
        for body, admitted in cases:
            with self.subTest(body=body):
                self.write("Panel.qml", f"import QtQuick\nItem {{ {body} }}")
                self.assertEqual(self.inspect(), (True, "", "") if admitted else (False, "unknown", "Panel.qml"))

    def test_review_url_reassignment(self):
        self.write("Card.qml", "import QtQuick\nItem {}")
        for body, admitted in (
            ('let url = "Gone.qml"; { url = "Card.qml"; }', True),
            ('let url = "Card.qml"; url = unknownUrl;', False),
            ('let url = "Card.qml"; url = "Gone.qml";', False),
            ('let url = "Card.qml"; { let url = "Gone.qml"; }', True),
            ('let url = "Card.qml"; if (flag) { url = "Gone.qml"; }', False),
        ):
            with self.subTest(body=body):
                self.write("Panel.qml", f"import QtQuick\nItem {{ Component.onCompleted: {{ {body} Qt.createComponent(url); }} }}")
                self.assertEqual(self.inspect(), (True, "", "") if admitted else (False, "unknown", "Panel.qml"))

    def test_review_forward_loader_literal_and_string_member(self):
        self.write("Card.qml", "import QtQuick\nItem {}")
        self.write("Panel.qml", '''import QtQuick
            Loader {
                source: cardFile
                readonly property string cardFile: "Card.qml"
                property var head: cardFile[0]
            }''')
        self.assertEqual(self.inspect(), (True, "", ""))

    def test_implicit_components_and_singletons_are_inspected(self):
        self.write("Panel.qml", "import QtQuick\nCard { objectName: Knobs.name }")
        self.write("Card.qml", "import QtQuick\nItem {}")
        self.write("qmldir", "singleton Knobs 1.0 values/Knobs.qml\n")
        self.write("values/Knobs.qml", "pragma Singleton\nimport QtQuick\nQtObject { property string name: 'Card' }")
        self.assertEqual(self.inspect(), (True, "", ""))
        self.write("values/Knobs.qml", "pragma Singleton\nimport QtQuick\nQtObject { Component.onCompleted: Settings.save() }")
        self.assertEqual(self.inspect("new"), (False, "shell-write", "values/Knobs.qml"))

    def test_unreferenced_source_is_not_loaded_or_classified(self):
        self.write("Panel.qml", "import QtQuick\nItem {}")
        self.write("Other.qml", "import Quickshell\nFloatingWindow {}")
        self.assertEqual(self.inspect(), (True, "", ""))

    def test_never_admits_main_as_a_component(self):
        self.write("Panel.qml", "import QtQuick\nItem { Main {} }")
        self.write("Main.qml", "import QtQuick\nQtObject {}")
        self.assertEqual(self.inspect(), (False, "entry-role", "Main.qml"))

    def test_shell_settings_import_is_not_an_implicit_settings_entry(self):
        self.write("Panel.qml", "import QtQuick\nimport qs.Commons\nItem { property var bar: Settings.data.bar }")
        self.write("Settings.qml", "import QtQuick\nItem {}")
        self.assertEqual(self.inspect(excluded=("Settings.qml?v=2",)), (True, "", ""))
        self.write("Panel.qml", "import QtQuick\nSettings {}")
        self.assertEqual(self.inspect(excluded=("Settings.qml?v=2",)), (False, "entry-role", "Settings.qml"))

    def test_ordinary_imports_and_types_are_not_refusal_reasons(self):
        for text in ("import Unknown as A\nA.Item {}", "import QtQuick\nUnmappedType {}",
                     "import QtQuick\nimport QtQuick.Controls\nButton {}"):
            with self.subTest(text=text):
                self.write("Panel.qml", text)
                self.assertEqual(self.inspect(), (True, "", ""))

    def test_refuses_uninspectable_dynamic_code(self):
        for text in ("import QtQuick\nLoader { source: fileName }",
                     "import QtQuick\nItem { Component.onCompleted: Qt.createComponent(name) }"):
            with self.subTest(text=text):
                self.write("Panel.qml", text)
                self.assertEqual(self.inspect(), (False, "unknown", "Panel.qml"))

    def test_scans_static_loader_url_alternatives(self):
        self.write("Panel.qml", '''import QtQuick
            Loader { source: active ? Qt.resolvedUrl("pieces/Probe.qml") : "" }''')
        self.write("pieces/Probe.qml", "import QtQuick\nItem {}")
        self.assertEqual(self.inspect(), (True, "", ""))
        self.write("pieces/Probe.qml", "import Quickshell.Io\nProcess {}")
        self.assertEqual(self.inspect(), (True, "", ""))
        self.write("pieces/Probe.qml", "import Quickshell.Io\nProcess { running: true }")
        self.assertEqual(self.inspect(), (False, "process", "pieces/Probe.qml"))

    def test_scans_literal_generated_qml_but_not_unrelated_data_apis(self):
        for obj, verdict in (("Timer {}", (True, "", "")), ("Window {}", (False, "window", "Panel.qml"))):
            with self.subTest(obj=obj):
                qml = json.dumps(f"import QtQuick\n{obj}")
                self.write("Panel.qml", f'''import QtQuick
                    Item {{ Component.onCompleted: {{
                        const req = new XMLHttpRequest(); req.open("GET", "https://example.org");
                        Qt.createQmlObject({qml}, parent);
                    }} }}''')
                self.assertEqual(self.inspect(), verdict)

    def test_refuses_native_plugin_qmldir_and_escaping_imports(self):
        for text in ('import "pieces"\nCard {}', 'import "../elsewhere.js" as Code\nItem {}'):
            with self.subTest(text=text):
                self.write("Panel.qml", text)
                self.write("pieces/qmldir", "plugin something\nCard 1.0 Card.qml\n")
                self.assertEqual(self.inspect()[:2], (False, "unknown"))

    def test_changed_bytes_have_new_decision(self):
        self.write("Panel.qml", "import QtQuick\nItem {}")
        self.assertEqual(self.inspect("gen-7"), (True, "", ""))
        self.write("Panel.qml", "import QtQuick\nWindow {}")
        self.assertEqual(self.inspect("gen-8"), (False, "window", "Panel.qml"))


if __name__ == "__main__":
    unittest.main()
