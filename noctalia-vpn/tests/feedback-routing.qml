import QtQuick
import QtQuick.Window
import Quickshell
import ".." as Vpn

ShellRoot {
  id: fixture
  property var notices: []
  property int pingCount: 0
  property int dnsCount: 0
  property var fakeMain: ({
    servers: [], rules: [], subscriptions: [], presets: [], running: false, busy: false,
    activeServerId: "", activeServer: () => null, proxyMode: "", mode: "", bridgeReady: false,
    statusLevel: "", statusMessage: "", statusReason: "", transportPort: 0, muxPort: 0,
    killSwitch: false, showPingInBar: false, showTrafficInBar: false,
    trafficRecv: 0, trafficSent: 0, trafficUptime: 0,
    healthDownMbps: 0, healthUpMbps: 0, healthJitterMs: 0, healthLatencyMs: 0,
    formatBytes: () => "0", formatDuration: () => "0",
    pingServer(id, reply) { if (id === "saved") fixture.pingCount++; reply(42); },
    callBackend(method, args, reply) {
      if (method === "CheckDnsLeak" && args.length === 0) fixture.dnsCount++;
      reply(null, { leaking: false, dns_servers: ["192.0.2.1"] });
    },
    toastWarn() { fixture.notices.push("unexpected warning"); }
  })

  Window {
    width: 420
    height: 700
    Vpn.Panel { id: panel; anchors.fill: parent; settingsOpen: true; settingsTab: "advanced" }
  }

  function findCheck(item) {
    if (item.children.some(child => child.text === "Check")) {
      const button = item.children.find(child => typeof child.clicked === "function");
      if (button) return button;
    }
    for (const child of item.children) {
      const button = findCheck(child);
      if (button) return button;
    }
    return null;
  }

  function run(): void {
    const check = findCheck(panel);
    if (!check) { console.error("DNS check control not present"); Qt.exit(1); return; }
    for (const available of [false, true]) {
      const api = { mainInstance: fakeMain, pluginSettings: {}, translationVersion: 0,
        tr: key => "!!" + key + "!!" };
      if (available) api.showToast = (item, request) => {
        fixture.notices.push((item === panel ? request.kind : "wrong item") + ":" + request.title);
        return false;
      };
      panel.pluginApi = api;
      check.clicked(null);
      panel.serverEditorPayload = { id: "saved", address: "fixture.invalid", port: 443 };
      panel.testEditorConnection();
      panel.serverEditorPayload = { address: "fixture.invalid", port: 443 };
      panel.testEditorConnection();
      panel.importShareLinkFromClipboard();
    }
    const expected = ["notice:DNS OK · 192.0.2.1", "notice:Ping 42 ms", "notice:Save first to enable a live test",
      "notice:Paste share links via Settings → Subs (base64 or plain list)"];
    if (pingCount !== 2 || dnsCount !== 2 || notices.join("|") !== expected.join("|")) {
      console.error("Unexpected Noctalia VPN feedback", pingCount, dnsCount, notices.join("|"));
      Qt.exit(1);
    } else {
      console.log("PASS Noctalia VPN optional and refused feedback");
      Qt.quit();
    }
  }

  Component.onCompleted: Qt.callLater(run)
}
