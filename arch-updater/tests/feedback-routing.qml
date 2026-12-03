import QtQuick
import Quickshell
import ".." as Arch

ShellRoot {
    id: fixture
    property var calls: []

    Arch.ArchUpdaterQueryWorker {
        id: worker
        active: false
        configuration: ({ systemCmd: "true", aur: false, flatpak: false, noctalia: false })
        actionSettings: () => ({ toast: true })
        backgroundFeedback: toast => fixture.calls.push("revision:" + toast.kind)
    }

    function run(): void {
        const launcher = toast => fixture.calls.push("launcher:" + toast.kind + ":" + worker.refreshing);
        worker.refresh(launcher);
        worker.active = true;
        worker.refresh(launcher);
        worker.refresh();
        worker.openHomepage("unknown", "example", toast => fixture.calls.push("panel:" + toast.kind));
        worker.openHomepage("unknown", "example");
        worker.active = false;
        if (fixture.calls.join("|") !== "launcher:notice:false|revision:notice|panel:error|revision:error") {
            console.error("unexpected origin and order", fixture.calls.join("|"));
            Qt.exit(1);
            return;
        }
        console.log("PASS Arch feedback");
        Qt.quit();
    }

    Component.onCompleted: Qt.callLater(run)
}
