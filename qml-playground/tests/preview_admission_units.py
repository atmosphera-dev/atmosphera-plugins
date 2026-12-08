#!/usr/bin/env python3
"""VM-only unit tests for the static preview admission decisions."""

import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from preview_admission import CALL_RESULT, inspect_preview_tree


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
            with self.subTest(body=body), patch("preview_admission.shell_mutator", side_effect=fixture_mutator), \
                    patch("preview_admission.shell_singleton", side_effect=lambda m, n: (m, n) == ("Example", "Demo")):
                self.write("Panel.qml", f"import QtQuick\nimport Example as Example\nItem {{ function action() {{ {body} }} }}")
                self.assertEqual(self.inspect(), (True, "", "") if admitted else (False, "shell-write", "Panel.qml"))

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

    def test_comments_and_ordinary_text_are_not_code(self):
        self.write("Panel.qml", '''import QtQuick
            // import Unexpected
            Item { /* Window {} */ property string title: "Process, execDetached, Settings" }
        ''')
        self.assertEqual(self.inspect(), (True, "", ""))

    def test_process_is_refused_even_if_dormant(self):
        self.write("Panel.qml", "import QtQuick\nimport Quickshell.Io as IO\nItem {\nproperty var pluginApi\nIO.Process { running: false }\n}")
        self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_detached_process_reference_is_refused(self):
        self.write("Panel.qml", "import QtQuick\nimport Quickshell as QS\nItem { property var start: QS.Quickshell.execDetached }")
        self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_literal_index_on_quickshell_is_a_process_reference(self):
        self.write("Panel.qml", '''import QtQuick
            import Quickshell as QS
            Item { property var run: QS.Quickshell["execDetached"] }''')
        self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_process_member_inside_template_uses_alias_and_constant_index(self):
        self.write("Panel.qml", '''import QtQuick
            import Quickshell as QS
            Item { function run() {
                const key = "execDetached";
                const runner = QS.Quickshell;
                return `plain Settings ${runner?.[key]}`;
            } }''')
        self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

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
