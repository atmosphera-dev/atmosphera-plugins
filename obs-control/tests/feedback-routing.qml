import QtQuick
import Quickshell
import ".." as Obs

ShellRoot {
    id: fixture
    property var request: null
    property var opened: []

    Obs.Main {
        id: obs
        pluginApi: ({ tr: key => key, showToast: toast => { fixture.request = toast; } })
        function openVideosForPolicy(policy) { fixture.opened.push(policy.videosPath); }
    }

    function run(): void {
        const payload = { title: "Stopped", body: "Saved", openVideos: true };
        const policy = { openVideosAfterStop: true, videosPath: "/recordings", videosOpener: "/usr/bin/true" };
        obs.showActionToast(payload, policy);
        const toast = fixture.request;
        if (!toast || toast.title !== "Stopped" || toast.description !== "Saved"
            || toast.action?.label !== "toast.actions.open_videos") {
            console.error("missing OBS success action");
            Qt.exit(1);
            return;
        }
        toast.action.onTriggered();
        obs._lifetime.alive = false;
        toast.action.onTriggered();
        policy.openVideosAfterStop = false;
        obs.showActionToast(payload, policy);
        if (fixture.opened.join("|") !== "/recordings" || fixture.request?.action !== undefined) {
            console.error("OBS action ignored its policy or outlived its revision");
            Qt.exit(1);
            return;
        }
        console.log("PASS OBS feedback");
        Qt.quit();
    }

    Component.onCompleted: Qt.callLater(run)
}
