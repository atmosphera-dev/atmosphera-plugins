import json
import re
import subprocess
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory


class CustomButtonLengths(unittest.TestCase):
    def test_both_spinboxes_read_the_declared_defaults(self):
        plugin = Path(__file__).resolve().parents[2] / "playground-example-custom-button"
        metadata = json.loads((plugin / "manifest.json").read_text())["metadata"]["defaultSettings"]
        page = (plugin / "BarSettings.qml").read_text()
        bindings = []
        for axis in ("horizontal", "vertical"):
            block = page.split(f"id: {axis}LengthInput", 1)[1].split("\n      }", 1)[0]
            bindings.append(re.search(r"^\s*defaultValue: (.+)$", block, re.M)[1])
        with TemporaryDirectory() as work:
            spec = Path(work) / "tst_custom_button_length_defaults.qml"
            spec.write_text(f"""import QtQuick
import QtTest
TestCase {{
  id: root
  name: "CustomButtonLengthDefaults"
  readonly property var widgetMetadata: ({json.dumps(metadata)})
  readonly property var horizontal: {bindings[0]}
  readonly property var vertical: {bindings[1]}
  function test_declared_defaults() {{
    compare(horizontal, widgetMetadata.maxTextLengthHorizontal);
    compare(vertical, widgetMetadata.maxTextLengthVertical);
  }}
}}
""")
            run = subprocess.run(["/usr/lib/qt6/bin/qmltestrunner", "-input", str(spec)],
                                 text=True, capture_output=True, timeout=30)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
