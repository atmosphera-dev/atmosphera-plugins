// SPDX-License-Identifier: GPL-3.0-only
.pragma library

function shiftMonth(month, offset) {
  return new Date(month.getFullYear(), month.getMonth() + offset, 1);
}

// Convert Qt's Monday=1 ... Sunday=7 to JavaScript's Sunday=0.
function visibleDays(month, firstDay) {
  const first = shiftMonth(month, 0);
  const leading = (first.getDay() - firstDay + 7) % 7;
  return Array.from({length: 42}, (_, index) =>
    new Date(first.getFullYear(), first.getMonth(), 1 - leading + index));
}
