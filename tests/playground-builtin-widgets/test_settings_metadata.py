import json
import tempfile
import unittest
from pathlib import Path

from settings_metadata import check_editor_metadata


class SettingsMetadataTests(unittest.TestCase):
    def test_checks_new_generic_pages_and_reports_refusal(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        compiler = root / "Scripts/python/src/settings/plugin-schema.py"
        compiler.parent.mkdir(parents=True)
        compiler.write_text("""
import json
class shared:
    @staticmethod
    def load(path):
        return json.loads(path.read_text())
def editor_metadata(manifest, overlays):
    ready = overlays['ready'].get(manifest['id'], False)
    return {'ready': ready, 'error': 'settings-editor-usage-missing'}
""", encoding="utf-8")
        overlays = root / "Configs/plugin-settings-overlays.json"
        overlays.parent.mkdir()
        overlays.write_text('{"ready": {"playground-example-ready": true}}', encoding="utf-8")
        for name, version, entry in (
            ("ready", "1.0.0", "settings"),
            ("new-copy", "1.0.0", "settings"),
            ("clock", "1.0.4", "settings"),
            ("forecast", "1.0.0", "desktopWidgetSettings"),
        ):
            package = root / f"playground-example-{name}"
            package.mkdir()
            (package / "manifest.json").write_text(json.dumps({
                "id": package.name, "version": version, "entryPoints": {entry: "Settings.qml"},
            }), encoding="utf-8")
        with self.assertRaises(RuntimeError) as error:
            check_editor_metadata(root, root)
        self.assertEqual(str(error.exception).splitlines()[1:], [
            "playground-example-new-copy 1.0.0: settings-editor-usage-missing",
        ])
