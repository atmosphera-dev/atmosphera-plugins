import subprocess
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from fixture_ipc import click_and_wait


class MotionProbe(unittest.TestCase):
    def test_flickable_watcher_reports_motion_across_polls(self):
        probe = Path(__file__).with_name("motion-probe.inc").read_text()
        probe = probe.replace("Quickshell.screens", "fixture.screens")
        with TemporaryDirectory() as work:
            spec = Path(work) / "tst_motion_probe.qml"
            spec.write_text("import QtQuick\nimport QtTest\nItem {\n" + probe + """
  id: fixture
  width: 320
  height: 240
  readonly property var screens: [{name: "test", x: 0, y: 0, width: 1920, height: 1080}]
  component IpcHandler: QtObject { property string target }
  Flickable {
    id: viewport
    x: 20
    y: 20
    width: 180
    height: 140
    contentWidth: width
    contentHeight: 2 * height
    clip: true
    TextEdit { text: "source" }
  }
  TestCase {
    name: "MotionProbe"
    when: windowShown
    function poll() {
      return JSON.parse(motionProbe.state([["viewport", viewport]], "viewport"));
    }
    function test_flickableWatcher() {
      const first = poll();
      verify(motionProbe.watcher.parent !== viewport, "Qt must reparent the handler in this fixture");
      compare(poll().geometry[0], first.geometry[0], "receiver id changed across polls");
      mouseMove(viewport, viewport.width / 2, viewport.height / 2);
      tryVerify(() => poll().motion !== null);
      const delivered = poll();
      compare(delivered.geometry[0], first.geometry[0]);
      compare(delivered.motion.point, delivered.point);
    }
  }
}
""")
            run = subprocess.run(["/usr/lib/qt6/bin/qmltestrunner", "-input", str(spec)],
                                 text=True, capture_output=True, timeout=30)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)


class MotionFixture:
    def __init__(self, pointer=(0, 0)):
        self.events = []
        self.point = (15, 20)
        self.geometry = 1
        self.pointer = pointer
        self.pending = None
        self.motion = {"sequence": 1, "point": (15, 20)}
        self.before_poll = None

    def resolve(self):
        return {"point": self.point, "alternate": (self.point[0] + 3, self.point[1]),
                "geometry": self.geometry, "motion": self.motion, "hit": "Settings"}

    def send(self, gesture, *args):
        self.events.append((gesture, *args))
        if gesture == "move" and args != self.pointer:
            self.pending = args
        if gesture == "button" and args == ("down",):
            assert self.pointer == self.point and self.motion["point"] == self.point

    def deliver(self):
        if self.pending is not None:
            self.pointer = self.pending
            self.pending = None
            self.motion = {"sequence": self.motion["sequence"] + 1, "point": self.pointer}
            self.events.append(("motion", *self.pointer))

    def wait(self, check, what):
        for _ in range(12):
            if value := check():
                return value
            if self.before_poll is not None:
                self.before_poll()
            self.deliver()
        raise AssertionError(what)

    def click(self):
        return click_and_wait(self.send, self.wait, self.resolve, lambda: True, "Settings did not open",
                              pointer=lambda: self.pointer, name="Settings")


class FreshMotion(unittest.TestCase):
    def test_layer_origin_comes_from_local_delivery_not_nominal_geometry(self):
        events = []
        local = (15, 20)
        seed = (15, 20)
        screen_center = (23, 20)
        motion = None

        def resolve():
            return {"point": seed, "geometry": 1, "hit": "Settings", "motion": motion,
                    "layer": {"center": local, "alternate": (18, 20), "calibration": motion,
                              "seed": seed, "otherSeed": (15, 23),
                              "extent": (1920, 1080)}}

        def send(gesture, *args):
            nonlocal motion
            events.append((gesture, *args))
            if gesture == "move":
                x, y = args
                motion = {"sequence": 1 if motion is None else motion["sequence"] + 1,
                          "local": (x * 1920 / 1919 - 8, y * 1080 / 1079), "point": (x - 8, y)}

        wait = MotionFixture().wait
        click_and_wait(send, wait, resolve, lambda: True, "offset layer", name="Settings")
        self.assertEqual(events, [("move", *seed), ("move", *screen_center),
                                  ("button", "down"), ("button", "up")])

    def test_late_motion_must_precede_press(self):
        fixture = MotionFixture()
        fixture.click()
        self.assertEqual(fixture.events, [("move", 15, 20), ("motion", 15, 20),
                                          ("button", "down"), ("button", "up")])

    def test_window_moves_before_delivery(self):
        fixture = MotionFixture()

        def relocate():
            fixture.geometry += 1
            fixture.point = (40, 50)
            fixture.before_poll = None

        fixture.before_poll = relocate
        fixture.click()
        self.assertEqual(fixture.events, [("move", 15, 20), ("motion", 15, 20), ("move", 40, 50),
                                          ("motion", 40, 50), ("button", "down"), ("button", "up")])

    def test_already_at_center_needs_a_fresh_center_receipt_after_the_alternate(self):
        fixture = MotionFixture(pointer=(15, 20))
        fixture.send("move", 15, 20)
        fixture.deliver()
        self.assertEqual(fixture.motion["sequence"], 1)
        fixture.events.clear()
        fixture.click()
        self.assertEqual(fixture.events, [("move", 18, 20), ("motion", 18, 20),
                                          ("move", 15, 20), ("motion", 15, 20),
                                          ("button", "down"), ("button", "up")])

    def test_coordinate_only_call_fails_closed(self):
        fixture = MotionFixture()
        with self.assertRaisesRegex(ValueError, "live target"):
            click_and_wait(fixture.send, fixture.wait, (15, 20), lambda: True, "not a live target")
        self.assertFalse(fixture.events)
