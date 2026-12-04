import QtQuick
import Quickshell
import ".." as Overview

ShellRoot {
    id: fixture
    property bool grant: false
    property var closeLauncher: null
    property var request: null

    Item { id: origin }

    Overview.Main {
        id: overview
        inOverview: false
        pluginApi: ({ requestLauncher: (item, options, onClosed) => {
            fixture.request = { item, options };
            fixture.closeLauncher = onClosed;
            return fixture.grant;
        } })
    }

    function run(): void {
        overview.openLauncherFromOverview(origin, "Å");
        if (overview.launcherOpen || request?.item !== origin || request?.options.action !== "open" || request?.options.query !== "Å") {
            console.error("overview lost its origin or retained a denied launcher");
            Qt.exit(1);
            return;
        }
        grant = true;
        overview.inOverview = true;
        overview.openLauncherFromOverview(origin, "a");
        const old = closeLauncher;
        overview.inOverview = false;
        overview.inOverview = true;
        overview.openLauncherFromOverview(origin, "b");
        old();
        if (!overview.launcherOpen) {
            console.error("old close ended the current overview handoff");
            Qt.exit(1);
            return;
        }
        closeLauncher();
        if (overview.launcherOpen) {
            console.error("current close did not end the overview handoff");
            Qt.exit(1);
            return;
        }
        console.log("PASS overview launcher handoff");
        Qt.quit();
    }

    Component.onCompleted: Qt.callLater(run)
}
