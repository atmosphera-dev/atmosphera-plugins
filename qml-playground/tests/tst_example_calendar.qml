import QtQuick
import QtTest
import "../../playground-example-clock/Calendar.js" as Calendar

TestCase {
  name: "ExampleCalendar"

  function test_rollover() {
    compare(Calendar.shiftMonth(new Date(2025, 11, 31), 1), new Date(2026, 0, 1));
    compare(Calendar.shiftMonth(new Date(2026, 0, 31), -1), new Date(2025, 11, 1));
  }

  function test_sundayFirstLeapFebruary() {
    const days = Calendar.visibleDays(new Date(2032, 1, 20), Qt.Sunday);
    compare(days.length, 42);
    compare(days[0], new Date(2032, 1, 1));
    compare(days[28], new Date(2032, 1, 29));
    compare(days[29], new Date(2032, 2, 1));
    compare(days[41], new Date(2032, 2, 13));
  }
}
