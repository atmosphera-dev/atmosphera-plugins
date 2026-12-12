// SPDX-License-Identifier: GPL-3.0-only
.pragma library

function shiftMonth(month, offset) {
  return new Date(month.getFullYear(), month.getMonth() + offset, 1);
}

// Include the adjacent dates needed to fill the first and last visible weeks.
// Qt's Sunday=7 and JavaScript's Sunday=0 both map to zero modulo seven.
function visibleDays(month, firstDay) {
  const first = shiftMonth(month, 0);
  const last = new Date(first.getFullYear(), first.getMonth() + 1, 0);
  const leading = (first.getDay() - firstDay + 7) % 7;
  const trailing = (firstDay - last.getDay() - 1 + 7) % 7;
  return Array.from({length: leading + last.getDate() + trailing}, (_, index) =>
    new Date(first.getFullYear(), first.getMonth(), 1 - leading + index));
}

function weekNumber(date, firstDay) {
  const thursday = new Date(date.valueOf());
  thursday.setDate(thursday.getDate() + (4 - firstDay + 7) % 7);
  const firstWeek = new Date(thursday.getFullYear(), 0, 4);
  return 1 + Math.round((thursday - firstWeek) / (7 * 86400000));
}

function eventsOnDate(events, date) {
  const year = date.getFullYear();
  const month = date.getMonth();
  const day = date.getDate();
  const start = new Date(year, month, day).getTime() / 1000;
  const end = new Date(year, month, day + 1).getTime() / 1000;
  return events.filter(event => (event.start >= start && event.start < end)
    || (event.end > start && event.end <= end) || (event.start < start && event.end > end));
}

function appDate(date) {
  return `${(date.getMonth() + 1).toString().padStart(2, '0')}/${date.getDate().toString().padStart(2, '0')}/${date.getFullYear().toString().slice(-2)}`;
}
