import subprocess
import unittest
from pathlib import Path


class ClockAppointments(unittest.TestCase):
    def run_qml(self, name):
        spec = Path(__file__).with_name("tst_clock_appointments.qml")
        run = subprocess.run(["/usr/lib/qt6/bin/qmltestrunner", "-input", str(spec), f"ClockAppointments::{name}"],
                             capture_output=True, text=True, timeout=20)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)

    def test_unavailable_receipt_retries_once(self):
        self.run_qml("test_unavailable_receipt_retries_once")

    def test_context_change_replaces_retry(self):
        self.run_qml("test_context_change_replaces_retry")
