import QtQuick
import QtTest
import "../../playground-example-clock/Calendar.js" as Calendar
import "../../playground-example-clock/ClockFormat.js" as ClockFormat

TestCase {
  name: "ExampleCalendar"

  function test_formatInsertionKeepsSeparatorAtCursor() {
    compare(ClockFormat.insertToken("HH:mm ddd", 6, "AP"), {text: "HH:mm AP ddd", cursor: 9});
    compare(ClockFormat.insertToken("", 0, "HH"), {text: "HH ", cursor: 3});
  }

  function test_rollover() {
    compare(Calendar.shiftMonth(new Date(2025, 11, 31), 1), new Date(2026, 0, 1));
    compare(Calendar.shiftMonth(new Date(2026, 0, 31), -1), new Date(2025, 11, 1));
  }

  function test_sundayFirstLeapFebruary() {
    const days = Calendar.visibleDays(new Date(2032, 1, 20), Qt.Sunday);
    // The native card renders only the five weeks intersecting this month.
    compare(days.length, 35);
    compare(days[0], new Date(2032, 1, 1));
    compare(days[28], new Date(2032, 1, 29));
    compare(days[29], new Date(2032, 2, 1));
    compare(days[34], new Date(2032, 2, 6));
  }

  function test_adjacentYearDatesAndWeekNumbers() {
    const monday = Calendar.visibleDays(new Date(2026, 0, 1), Qt.Monday);
    compare(monday[0], new Date(2025, 11, 29));
    compare(Calendar.appDate(monday[0]), "12/29/25");
    compare(Calendar.weekNumber(monday[0], Qt.Monday), 1);
    const sunday = Calendar.visibleDays(new Date(2021, 0, 1), Qt.Sunday);
    compare(sunday[0], new Date(2020, 11, 27));
    compare(Calendar.weekNumber(sunday[0], Qt.Sunday), 53);
  }

  function test_eventDatesAtMidnight() {
    const date = new Date(2026, 0, 1);
    const start = date.getTime() / 1000;
    const end = new Date(2026, 0, 2).getTime() / 1000;
    const prior = {start: start - 30, end: start};
    const early = {start: start, end: start + 30};
    const spanning = {start: start - 30, end: end + 30};
    const late = {start: end, end: end + 30};
    compare(Calendar.eventsOnDate([prior, early, spanning, late], date), [early, spanning]);
  }
}
