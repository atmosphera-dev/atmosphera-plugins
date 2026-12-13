import shutil
import subprocess
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory


class ClockSettings(unittest.TestCase):
    def test_format_edit_and_reset(self):
        plugin = Path(__file__).resolve().parents[2] / "playground-example-clock"
        settings = (plugin / "Settings.qml").read_text()
        # Run the actual editor logic with a field owner and a plain TextInput.
        # The placed Settings witness drives the real shell controls and Reset.
        start = settings.index("  component FormatInput:")
        end = settings.index("\n  }\n", start) + len("\n  }")
        with TemporaryDirectory() as work:
            shutil.copyfile(plugin / "ClockFormat.js", Path(work) / "ClockFormat.js")
            spec = Path(work) / "tst_clock_settings.qml"
            spec.write_text('''import QtQuick
import QtTest
import "ClockFormat.js" as ClockFormat

Item {
  component NTextInput: Item {
    property alias text: input.text
    property alias inputItem: input
    property var defaultValue
    signal textEdited
    TextInput { id: input }
  }
''' + settings[start:end] + '''
  QtObject {
    id: fieldOwner
    property string value: "HH:mm"
    property string pendingIntent: ""
    property int writes: 0
    function set(text) {
      ++writes;
      value = text;
      pendingIntent = "set";
    }
  }
  FormatInput { id: format; defaultValue: "HH:mm"; field: fieldOwner }

  TestCase {
    name: "ClockSettings"
    function test_editAndReset() {
      compare(format.text, "HH:mm");
      format.text = "HH ";
      format.textEdited();
      compare(fieldOwner.value, "HH");
      compare(format.text, "HH ");

      format.inputItem.cursorPosition = 3;
      format.insertToken("mm");
      compare(format.text, "HH mm ");
      compare(format.inputItem.cursorPosition, 6);
      compare(fieldOwner.value, "HH mm");

      fieldOwner.value = "HH:mm";
      fieldOwner.pendingIntent = "reset";
      compare(format.text, "HH:mm");
      compare(fieldOwner.writes, 2);

      format.text = "HH:mm ";
      format.textEdited();
      fieldOwner.pendingIntent = "reset";
      compare(format.text, "HH:mm");
      compare(fieldOwner.writes, 3);
    }
  }
}
''')
            run = subprocess.run(["/usr/lib/qt6/bin/qmltestrunner", "-input", str(spec)],
                                 capture_output=True, text=True, timeout=20)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
