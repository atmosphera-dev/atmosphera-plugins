import QtQuick
import QtTest
import "../../playground-example-clock" as Clock

Item {
  id: host
  width: 100
  height: 100

  TestCase {
    id: spec
    name: "ClockAppointments"
    when: windowShown
    property var calls: []

    Component {
      id: source
      Clock.CalendarAppointments {
        monthDate: new Date(2026, 11, 1)
        pluginApi: ({requestCalendarMonth: spec.requestMonth})
      }
    }

    function requestMonth(origin, options, callback) {
      calls = calls.concat([{options, callback}]);
      return true;
    }

    function reply(index, status, appointments = []) {
      const call = calls[index];
      call.callback({year: call.options.year, month: call.options.month, status, appointments});
    }

    function start() {
      calls = [];
      const origin = createTemporaryObject(source, host);
      verify(origin);
      tryVerify(() => calls.length === 1);
      return origin;
    }

    function test_unavailable_receipt_retries_once() {
      const origin = start();
      reply(0, "unavailable");
      compare(origin.appointments.length, 0);
      tryVerify(() => calls.length === 2);
      compare(calls[1].options, calls[0].options);
      reply(1, "unavailable");
      compare(origin.appointments.length, 0);
      wait(1000);
      compare(calls.length, 2);
      origin.visible = false;
      origin.visible = true;
      tryVerify(() => calls.length === 3);
      reply(2, "unavailable");
      tryVerify(() => calls.length === 4);
      reply(3, "ready", [{summary: "Recovered"}]);
      compare(origin.appointments[0].summary, "Recovered");
    }

    function test_context_change_replaces_retry() {
      const origin = start();
      reply(0, "unavailable");
      origin.monthDate = new Date(2027, 0, 1);
      tryVerify(() => calls.length === 2);
      compare(calls[1].options, {year: 2027, month: 1});
      reply(0, "ready", [{summary: "Old month"}]);
      compare(origin.appointments.length, 0);
      reply(1, "unavailable");
      origin.visible = false;
      compare(origin.appointments.length, 0);
      origin.visible = true;
      tryVerify(() => calls.length === 3);
      compare(calls[2].options, {year: 2027, month: 1});
      reply(2, "ready", [{summary: "January"}]);
      compare(origin.appointments[0].summary, "January");
      wait(1000);
      compare(calls.length, 3);
    }
  }
}
