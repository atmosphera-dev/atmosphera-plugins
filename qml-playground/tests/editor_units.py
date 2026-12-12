import json
import tempfile
import unittest
from pathlib import Path

from editor import check_serving_panel


class ServingPanelTests(unittest.TestCase):
    def test_compares_serving_bytes_without_normalizing(self):
        file = "Panel.qml"
        draft = " Item { /* caf\u00e9 */ }\r\n"
        marked = draft.replace("Item {", 'Item { property string __pgLoc: "Panel.qml:1";')

        def mark(*args):
            self.assertEqual(args, ("m9Editor", "markedDraft", file, draft))
            return json.dumps(marked)

        with tempfile.TemporaryDirectory() as folder:
            staged = Path(folder) / file
            current = {"source": staged.as_uri()}
            staged.write_bytes(marked.encode("utf-8"))
            check_serving_panel(mark, current, file, draft, "stale preview")
            for changed in (marked.replace("\r\n", "\n"), marked.replace("caf\u00e9", "cafe")):
                staged.write_bytes(changed.encode("utf-8"))
                with self.assertRaisesRegex(AssertionError, "stale preview"):
                    check_serving_panel(mark, current, file, draft, "stale preview")
