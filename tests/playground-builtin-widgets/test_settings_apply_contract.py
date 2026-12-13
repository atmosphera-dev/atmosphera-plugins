"""Guard the shell's no-argument Settings hook against copied field setters."""

import json
import os
import re
import unittest
from pathlib import Path


class AudioSettingsApplyContract(unittest.TestCase):
    def test_settings_hooks_take_no_arguments(self):
        catalog = Path(os.environ.get("BUILTIN_WIDGET_CATALOG", Path(__file__).resolve().parents[2]))
        for slug, roles in (
            ("audio-visualizer", ("settings", "desktopWidgetSettings")),
            ("media", ("settings", "desktopWidgetSettings")),
            ("microphone", ("settings",)),
            ("volume", ("settings",)),
        ):
            plugin = catalog / f"playground-example-{slug}"
            entries = json.loads((plugin / "manifest.json").read_text())["entryPoints"]
            for role in roles:
                page = plugin / entries[role]
                with self.subTest(plugin=slug, page=page.name):
                    self.assertNotRegex(page.read_text(), re.compile(r"\bfunction\s+saveSettings\s*\(\s*[^)\s]"))


if __name__ == "__main__":
    unittest.main()
