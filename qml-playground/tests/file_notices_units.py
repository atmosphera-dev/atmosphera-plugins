"""Verify token-based standalone source notices."""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from file_notices import plugin_api_lines


class FileNoticeTests(unittest.TestCase):
    def test_plugin_api_marks_code_not_its_declaration_or_text(self):
        text = '''Item {
  property var pluginApi: null
  // pluginApi
  property string literal: "pluginApi"
  property var cfg: pluginApi?.settings ?? pluginApi?.fallback
  property string label: `literal pluginApi ${pluginApi?.text}`
}'''
        self.assertEqual(plugin_api_lines(text, "Meter.qml"), [5, 6])

    def test_script_use_and_invalid_text(self):
        self.assertEqual(plugin_api_lines("function get() { return pluginApi; }", "Scale.js"), [1])
        self.assertEqual(plugin_api_lines("'unclosed", "Meter.qml"), [])
