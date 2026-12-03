import QtQuick
import Quickshell
import ".." as Vpn

ShellRoot {
  id: fixture
  property int phase: 0
  property var calls: []
  property bool retired: false
  property var context: ({ current: () => !fixture.retired, settingsView: {} })
  property var quiet: ({ current: () => true, settingsView: { disableToastNotifications: true } })
  Vpn.Main { id: main; pluginApi: ({ tr: key => key }) }

  function run(): void {
    if (Quickshell.env("M4B_FIXTURE_COMMANDS") !== "1") { Qt.exit(2); return; }
    if (main.connectTo("success", context, request => fixture.calls.push(request.kind + ":" + request.title)) !== "accepted"
        || main.connectTo("busy", context, () => fixture.calls.push("busy")) !== "busy") {
      Qt.exit(1);
      return;
    }
    observe.start();
  }

  function next(): void {
    if (main._connectProc.running || main._disconnectProc.running) return;
    switch (phase++) {
    case 0:
      main.disconnectFrom("failure", context, request => fixture.calls.push(request.kind + ":" + request.title));
      break;
    case 1:
      main.connectTo("success", quiet, () => fixture.calls.push("quiet"));
      break;
    case 2:
      main.disconnectFrom("failure", context, () => {
        if (!fixture.retired) fixture.calls.push("retired delivery");
        return false;
      });
      retired = true;
      if (main.connectTo("busy", context, () => fixture.calls.push("stale")) !== "stale") Qt.exit(1);
      break;
    default:
      if (calls.join("|") !== "notice:toast.connectedTo|error:toast.disconnectionError") {
        console.error("Unexpected NM feedback", calls.join("|"));
        Qt.exit(1);
      } else {
        console.log("PASS NetworkManager VPN feedback");
        Qt.quit();
      }
    }
  }

  Timer { id: observe; interval: 20; repeat: true; onTriggered: fixture.next() }
  Timer { interval: 4000; running: true; onTriggered: Qt.exit(1) }
  Component.onCompleted: Qt.callLater(run)
}
