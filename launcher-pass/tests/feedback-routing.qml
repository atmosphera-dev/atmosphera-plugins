import QtQuick
import Quickshell
import Quickshell.Io
import ".." as Pass

ShellRoot {
  id: fixture

  property var events: []
  property int step: 0
  // The guest runner must prepend fixture-only pass, wl-copy and wtype to PATH.
  Pass.LauncherProvider {
    id: provider
    pluginApi: ({ tr: key => key, pluginSettings: { storePath: Quickshell.env("PASS_FIXTURE_STORE"), typeDelay: 0 } })
  }

  Pass.ResultProcess { id: failedCopy }

  Connections {
    target: failedCopy
    function onExited(code, status) {
      // Let every observer of this same exit finish before inspecting events.
      Qt.callLater(fixture.afterFailedCopy, code, status);
    }
  }

  Process {
    id: typed
    stdout: StdioCollector { id: typedOutput }
    onExited: function(code) { fixture.observeTyped(code, typedOutput.text.trim()); }
  }

  function check(condition, reason): bool {
    if (!condition) {
      console.error(reason, events.join("|"));
      Qt.exit(1);
    }
    return condition;
  }

  function view(label) {
    const origin = { close() {
      fixture.events.push("close:" + label);
      provider.launcher = null;
    } };
    provider.launcher = origin;
    return origin;
  }

  function host(label) {
    return { deferToast() {
      fixture.events.push("defer:" + label);
      return { show(request) { fixture.consume(label, request); } };
    } };
  }

  function activate(action, path, label): void {
    provider.selectedEntry = { path, data: { password: "synthetic", hasOtp: true, fields: [{ key: "user", value: "synthetic-user" }] } };
    provider.getPasswordFieldResults()[action].onActivate(host(label));
  }

  function consume(label, request): void {
    events.push("show:" + label);
    if (!check(request.kind === "notice" && request.title === "notification.copied", "Wrong copy notice")) return;
    switch (step++) {
    case 0:
      if (!check(events.join("|") === "defer:password|close:password|show:password", "Password order")) return;
      events = [];
      view("field");
      activate(5, "valid", "field");
      break;
    case 1:
      if (!check(events.join("|") === "defer:field|close:field|show:field", "Field order")) return;
      events = [];
      view("otp");
      activate(3, "valid", "otp");
      break;
    case 2:
      if (!check(events.join("|") === "defer:otp|close:otp|show:otp", "OTP order")) return;
      events = [];
      view("old");
      activate(3, "valid", "old");
      view("replacement");
      break;
    case 3:
      if (!check(events.join("|") === "defer:old|show:old" && !!provider.launcher, "OTP closed a replacement")) return;
      events = [];
      view("closed");
      activate(3, "valid", "closed");
      provider.launcher.close();
      break;
    case 4:
      if (!check(events.join("|") === "defer:closed|close:closed|show:closed" && !provider.launcher, "OTP did not report after close")) return;
      events = [];
      view("slow");
      activate(1, "slow", "slow");
      view("new");
      activate(1, "valid", "new");
      break;
    case 5:
      if (!check(events.join("|") === "defer:slow|close:slow|defer:new|close:new|show:new", "Superseded copy reported under the wrong receipt")) return;
      events = [];
      failedCopy.runResult(["pass", "-c", "fail"], () => fixture.events.push("failed-copy-reported"));
      break;
    default:
      check(false, "Unexpected receipt");
    }
  }

  function afterFailedCopy(code, status): void {
    if (!check(code === 7 && status === 0 && events.length === 0, "Failed child reported success or did not run")) return;
    view("type-original");
    activate(4, "valid", "type");
    view("type-replacement");
    typed.exec(["sh", "-c", 'while [ ! -f "$PASS_FIXTURE_STORE/typed" ]; do sleep .05; done; cat "$PASS_FIXTURE_STORE/typed"']);
  }

  function observeTyped(code, output): void {
    if (!check(code === 0 && output === "012345", "Unexpected OTP typing payload")) return;
    if (!check(events.join("|") === "close:type-replacement", "OTP typing must close the current launcher and not acquire a receipt")) return;
    console.log("PASS launcher-pass feedback");
    Qt.quit();
  }

  function start(): void {
    if (!check(Quickshell.env("M4B_FIXTURE_COMMANDS") === "1" && Quickshell.env("PASS_FIXTURE_STORE") !== "", "Fixture commands and store required")) return;
    view("password");
    activate(1, "valid", "password");
  }

  Component.onCompleted: Qt.callLater(start)
}
