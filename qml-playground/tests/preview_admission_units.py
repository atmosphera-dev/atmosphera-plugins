#!/usr/bin/env python3
"""VM-only unit tests for the static preview admission decisions."""

import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from preview_admission import inspect_preview_tree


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
