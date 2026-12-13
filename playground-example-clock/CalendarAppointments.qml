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
    retry.stop();
    ++_generation;
    _receipt = null;
    if (visible)
      Qt.callLater(requestMonth);
  }

  function requestMonth(allowRetry = true) {
    if (!visible || !pluginApi)
      return;
    const origin = root;
    const generation = _generation;
    const year = monthDate.getFullYear();
    const month = monthDate.getMonth() + 1;
    pluginApi.requestCalendarMonth(root, {year, month}, function receive(receipt) {
      if (!origin || !origin.visible || origin._generation !== generation || receipt.year !== year || receipt.month !== month)
        return;
      origin._receipt = receipt;
      if (allowRetry && receipt.status === "unavailable")
        retry.restart();
    });
  }

  Timer {
    id: retry
    interval: 750
    onTriggered: root.requestMonth(false)
  }

  onMonthDateChanged: scheduleRequest()
  onVisibleChanged: scheduleRequest()
  Component.onCompleted: scheduleRequest()
}
