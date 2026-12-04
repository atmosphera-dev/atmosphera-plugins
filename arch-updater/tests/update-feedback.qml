import QtQuick
import Quickshell
import ".." as Arch

ShellRoot {
  id: fixture
  property var events: []
  property var context: ({ current: () => true, settingsView: {
    updateCmd: "exit 7", systemCmd: "true", noctalia: false
  } })
  property var silentContext: ({ current: () => true, settingsView: {
    updateCmd: "exit 0", systemCmd: "true", noctalia: false, toast: false
  } })
  property int phase: 0

  Arch.Main { id: main }
  Arch.LauncherProvider {
    id: provider
    pluginApi: ({ mainInstance: main, settingsContext: fixture.context, tr: key => key })
  }

  function host(label) {
    return {
      showToast: request => fixture.events.push(label + ":immediate:" + request.title),
      deferToast() {
        fixture.events.push(label + ":receipt");
        return { show: request => fixture.events.push(label + ":completion:" + request.kind + ":" + request.title) };
      }
    };
  }

  function run(): void {
    const update = provider.commands().find(command => command.name === ">au-update");
    update.onActivate(host("first"));
    update.onActivate(host("busy"));
    deadline.start();
    observed.start();
  }

  function observe(): void {
    if (main.updating) return;
    if (phase === 0) {
      phase++;
      const accepted = main.settingsConsumerFor(silentContext).update(host("silent").showToast, host("silent").deferToast);
      if (!accepted || !main.updating) Qt.exit(1);
      return;
    }
    const expected = ["first:receipt", "busy:immediate:An update command is already running", "first:completion:error:Update command exited with status 7"];
    if (events.join("|") !== expected.join("|")) {
      console.error("Unexpected update feedback", events.join("|"));
      Qt.exit(1);
    } else {
      console.log("PASS Arch update feedback");
      Qt.quit();
    }
  }

  Timer { id: observed; interval: 20; repeat: true; onTriggered: fixture.observe() }
  Timer { id: deadline; interval: 4000; onTriggered: Qt.exit(1) }
  Component.onCompleted: Qt.callLater(run)
}
