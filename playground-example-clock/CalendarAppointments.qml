// SPDX-License-Identifier: GPL-3.0-only
import QtQuick

// One mounted origin for each month the grid displays.
Item {
  id: root
  required property var pluginApi
  required property date monthDate
  readonly property var appointments: visible && _receipt?.status === "ready" ? _receipt.appointments : []
  property var _receipt: null
  property int _generation: 0

  function scheduleRequest() {
    ++_generation;
    _receipt = null;
    if (visible)
      Qt.callLater(requestMonth);
  }

  function requestMonth() {
    if (!visible || !pluginApi)
      return;
    const origin = root;
    const generation = _generation;
    const year = monthDate.getFullYear();
    const month = monthDate.getMonth() + 1;
    pluginApi.requestCalendarMonth(root, {year, month}, function receive(receipt) {
      if (origin && origin.visible && origin._generation === generation && receipt.year === year && receipt.month === month)
        origin._receipt = receipt;
    });
  }

  onMonthDateChanged: scheduleRequest()
  onVisibleChanged: scheduleRequest()
  Component.onCompleted: scheduleRequest()
}
