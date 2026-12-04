import QtQuick
import Quickshell
import ".." as Vpn

ShellRoot {
  id: fixture
  property var calls: []
  property int phase: 0
  property var context: ({ current: () => true, settingsView: {} })
  property var quiet: ({ current: () => true, settingsView: { showNotifications: false } })
  Vpn.Main { id: main; pluginApi: ({ tr: key => key }) }

  function run(): void {
    if (Quickshell.env("M4B_FIXTURE_COMMANDS") !== "1") { Qt.exit(2); return; }
    const client = main.settingsConsumerFor(context);
    client.connectTo("failure", request => { fixture.calls.push(request.kind + ":" + request.title); return false; });
    client.connectTo("busy", () => fixture.calls.push("busy"));
    observe.start();
  }

  function next(): void {
    if (main._connectProc.running) return;
    switch (phase++) {
    case 0:
      main.settingsConsumerFor(quiet).connectTo("failure", () => fixture.calls.push("quiet"));
      break;
    case 1:
      main.settingsConsumerFor(context).connectTo("success", () => fixture.calls.push("success"));
      break;
    default:
      if (calls.join("|") !== "error:errors.connect") {
        console.error("Unexpected OpenVPN feedback", calls.join("|"));
        Qt.exit(1);
      } else {
        console.log("PASS OpenVPN feedback");
        Qt.quit();
      }
    }
  }

  Timer { id: observe; interval: 20; repeat: true; onTriggered: fixture.next() }
  Timer { interval: 4000; running: true; onTriggered: Qt.exit(1) }
  Component.onCompleted: Qt.callLater(run)
}
