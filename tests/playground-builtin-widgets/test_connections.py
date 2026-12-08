import json
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import Mock, patch

from connections import IPC, Connections, airplane_available, placement, vpn_rows_match
from fixture_ipc import read


class ConnectionReceipts(unittest.TestCase):
    def test_ipc_reads_json_and_normalizes_empty_response(self):
        call = Mock(side_effect=['{"ready": true}', ""])
        self.assertEqual(read(call, IPC, "geometry", "bar"), {"ready": True})
        call.assert_called_once_with(IPC, "geometry", "bar")
        self.assertIsNone(read(call, IPC, "geometry", "panel"))

    def test_placement_uses_instance_settings_only_for_plugins(self):
        fields = {"showCounter": True}
        self.assertEqual(placement("NotificationHistory", plugin=False, fields=fields),
                         {"id": "NotificationHistory", **fields})
        self.assertEqual(placement("plugin:key", plugin=True, fields=fields),
                         {"id": "plugin:key", "instanceSettings": fields})

    def test_notification_ids_are_role_specific(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "config/settings").mkdir(parents=True)
            (root / "VERSION").write_text("0.14.0\n")
            def put_json(path, value):
                path.write_text(json.dumps(value))

            driver = Mock(spec=["put_json"])
            driver.put_json.side_effect = put_json
            Connections("cold", False, driver=driver).prepare(root, root, "fixture:owner")
            bar = json.loads((root / "config/settings/bar.json").read_text())
            center = json.loads((root / "config/settings/controlCenter.json").read_text())
            bar_ids = {row["id"] for row in bar["widgets"]["left"]}
            shortcut_ids = {row["id"] for row in center["shortcuts"]["left"]}
            self.assertIn("NotificationHistory", bar_ids)
            self.assertIn("Notifications", shortcut_ids)
            self.assertNotIn("NotificationHistory", shortcut_ids)
            self.assertNotIn("Notifications", bar_ids)

    def test_vpn_menu_matches_real_rows_and_empty_state(self):
        settings = {"action": "widget-settings"}
        connect = {"pluginId": "connect:second", "enabled": True}
        disconnect = {"pluginId": "disconnect:first", "enabled": True}
        menu = {"active": ["first"], "inactive": ["second"], "rows": [disconnect, connect, settings]}
        self.assertTrue(vpn_rows_match(menu))
        self.assertFalse(vpn_rows_match({**menu, "rows": [disconnect, disconnect, settings]}))
        self.assertFalse(vpn_rows_match({**menu, "rows": [disconnect, {**connect, "enabled": False}, settings]}))
        self.assertTrue(vpn_rows_match({"active": [], "inactive": [], "rows": [settings]}))
        self.assertFalse(vpn_rows_match({"active": [], "inactive": [], "rows": []}))

    def test_airplane_requires_both_radios_not_their_enabled_state(self):
        for wifi in (False, True):
            for bluetooth in (False, True):
                with self.subTest(wifi=wifi, bluetooth=bluetooth):
                    self.assertEqual(airplane_available({"wifiAvailable": wifi, "wifiEnabled": True,
                                                        "bluetoothAvailable": bluetooth, "bluetoothEnabled": False}),
                                     wifi and bluetooth)

    def test_admission_waits_for_current_final_attempt(self):
        bar = {"barWidget": "BarWidget.qml"}
        rows = [{"key": "key", "role": "barWidget", "edge": edge, "file": bar["barWidget"],
                 "attempt": {"status": "static-refusal", "generation": 3}}
                for edge in ("top", "right", "bottom", "left")]
        ticket = {"generation": 3, "entries": {"barWidget": {"admitted": False}}}

        def receipts(_call, target, method, *args):
            return ticket if (target, method) == (IPC, "admissions") else {"islands": rows}

        with patch("connections.read", side_effect=receipts):
            self.assertEqual(Connections.settled(None, "key", bar), rows)
            rows[-1]["attempt"]["generation"] = 2
            self.assertIsNone(Connections.settled(None, "key", bar))
            rows[-1]["attempt"] = {"status": "waiting"}
            self.assertIsNone(Connections.settled(None, "key", bar))
