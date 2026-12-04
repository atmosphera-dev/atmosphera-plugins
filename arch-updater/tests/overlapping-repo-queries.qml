import QtQuick
import Quickshell
import ".." as Arch

ShellRoot {
  id: fixture

  property var events: []
  property var updates: [
    { source: "system", id: "m4b-first", name: "first", oldVer: "1", newVer: "2" },
    { source: "system", id: "m4b-second", name: "second", oldVer: "1", newVer: "2" }
  ]

  Arch.Main { id: main }
  Arch.LauncherProvider {
    id: provider
    pluginApi: ({ pluginDir: ".", mainInstance: {
      openURL: (source, name, notify) => main.openURL(source, name, notify),
      settingsConsumerFor: () => ({ updates: fixture.updates })
    } })
  }

  function host(label) {
    return { deferToast() {
      fixture.events.push("defer:" + label);
      return { show(request) { fixture.observe(label, request); } };
    } };
  }

  function observe(label, request): void {
    events.push(label + ":" + request.kind + ":" + request.title);
    const expected = ["defer:first", "defer:second",
      "first:error:Failed to match repo: m4b-unmapped-first",
      "second:error:Failed to match repo: m4b-unmapped-second"];
    if (events.some((value, index) => value !== expected[index])) {
      console.error("Misrouted query receipt", events.join("|"));
      Qt.exit(1);
    } else if (events.length === expected.length) {
      console.log("PASS Arch overlapping query receipts", events.join("|"));
      Qt.quit();
    }
  }

  function run(): void {
    if (Quickshell.env("M4B_FIXTURE_COMMANDS") !== "1") {
      console.error("Fixture-only pacman required");
      Qt.exit(2);
      return;
    }
    const results = provider.getResults(">au-search");
    // Submit both in one event turn before either Process can emit exited.
    results[0].onActivate(host("first"));
    results[1].onActivate(host("second"));
  }

  Component.onCompleted: Qt.callLater(run)
}
