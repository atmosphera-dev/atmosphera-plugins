import QtQuick
import Quickshell
import qs.Services.Compositor
import ".." as Screenshot

// On niri, put a successful stub for the screenshot command on PATH.
ShellRoot {
    id: fixture
    property string phase: "start"

    function check(ok: bool, message: string): void {
        if (!ok) {
            console.error(message);
            Qt.exit(1);
        }
    }

    function receive(kind: string, key: string, icon: string): void {
        const ok = phase === "pending" && kind === "notice" && key === "notification.success" && icon === "camera";
        check(ok, "screenshot completion must reach its caller after admission");
        phase = "done";
        if (ok) {
            console.log("PASS screenshot feedback");
            Qt.quit();
        }
    }

    Screenshot.ScreenshotHelper { id: helper; notify: fixture.receive }

    function run(): void {
        CompositorService.isNiri = true;
        check(helper.takeScreenshot("region"), "first screenshot was not admitted");
        check(phase === "start", "completion reported in the admission turn");
        check(!helper.takeScreenshot("region"), "a second command replaced the in-flight screenshot");
        phase = "pending";
    }

    Component.onCompleted: Qt.callLater(run)
}
