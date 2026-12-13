import json
import unittest
from pathlib import Path


class PromiseSourceTests(unittest.TestCase):
    def test_catalog_plugin_sources_do_not_use_promise_finally(self):
        catalog = Path(__file__).resolve().parents[2]
        plugins = json.loads((catalog / "registry.json").read_text(encoding="utf-8"))["plugins"]
        matches = []
        for plugin in plugins:
            for path in sorted((catalog / plugin["id"]).rglob("*")):
                if not path.is_file() or path.suffix not in {".qml", ".js", ".mjs"}:
                    continue
                for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                    if ".finally(" in line:
                        matches.append(f"{path.relative_to(catalog)}:{number}")
        self.assertFalse(matches, "Qt QML does not support Promise.finally:\n" + "\n".join(matches))
