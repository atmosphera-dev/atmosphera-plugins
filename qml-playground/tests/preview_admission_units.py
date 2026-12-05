#!/usr/bin/env python3
"""VM-only unit tests for the static preview admission decisions."""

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

    def test_comments_and_ordinary_text_are_not_code(self):
        self.write("Panel.qml", '''import QtQuick
            // import Unexpected
            Item { /* Window {} */ property string title: "Process, execDetached, Settings" }
        ''')
        self.assertEqual(self.inspect(), (True, "", ""))

    def test_process_is_refused_even_if_dormant(self):
        self.write("Panel.qml", "import QtQuick\nimport Quickshell.Io as IO\nItem { IO.Process { running: false } }")
        self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_detached_process_reference_is_refused(self):
        self.write("Panel.qml", "import QtQuick\nimport Quickshell as QS\nItem { property var start: QS.Quickshell.execDetached }")
        self.assertEqual(self.inspect(), (False, "process", "Panel.qml"))

    def test_window_is_refused_through_aliased_base(self):
        self.write("Panel.qml", 'import "pieces" as P\nP.Card {}')
        self.write("pieces/qmldir", "Card 1.0 Base.qml\n")
        self.write("pieces/Base.qml", "import QtQuick.Window as W\nW.Window {}")
        self.assertEqual(self.inspect(), (False, "window", "pieces/Base.qml"))

    def test_core_write_is_refused_through_transitive_js(self):
        self.write("Panel.qml", 'import QtQuick\nimport "helpers.js" as Helpers\nItem {}')
        self.write("helpers.js", '.pragma library\n.import "util/Write.js" as Write\n')
        self.write("util/Write.js", "function save() { const settings = Settings.data; settings.panel = {}; }")
        self.assertEqual(self.inspect(), (False, "shell-write", "util/Write.js"))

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

    def test_refuses_unknown_import_type_and_dynamic_sources(self):
        for text in ("import Unknown as A\nA.Item {}", "import QtQuick\nUnmappedType {}",
                     "import QtQuick\nLoader { source: fileName }",
                     "import QtQuick\nItem { Component.onCompleted: Qt.createComponent(name) }"):
            with self.subTest(text=text):
                self.write("Panel.qml", text)
                self.assertEqual(self.inspect(), (False, "unknown", "Panel.qml"))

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
