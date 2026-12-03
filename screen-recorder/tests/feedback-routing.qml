import QtQuick
import Quickshell
import ".." as Recorder

ShellRoot {
    id: fixture
    property var request: null
    property var opened: []

    Recorder.Main {
        id: recorder
        pluginApi: ({ tr: key => key, showToast: toast => { fixture.request = toast; } })
        function openFile(path) { fixture.opened.push(path); }
    }

    function run(): void {
        const api = recorder.pluginApi;
        let current = true;
        const policy = { context: { current: () => current } };

        recorder.pluginApi = null;
        recorder.showSavedToast("absent", "absent.mkv", policy);
        recorder.pluginApi = api;
        for (const [title, path] of [["recording", "record.mkv"], ["fallback", "fallback.mkv"], ["replay", "replay.mkv"]]) {
            fixture.request = null;
            current = true;
            recorder.showSavedToast(title, path, policy);
            const toast = fixture.request;
            if (!toast || toast.kind !== "notice" || toast.title !== title || toast.description !== path
                || toast.icon !== "video" || toast.action?.label !== "messages.open-file") {
                console.error("missing saved-file action", title);
                Qt.exit(1);
                return;
            }
            const before = fixture.opened.length;
            toast.action.onTriggered();
            current = false;
            toast.action.onTriggered();
            if (fixture.opened.length !== before + 1 || fixture.opened[before] !== path) {
                console.error("action opened the wrong file or outlived its policy", title);
                Qt.exit(1);
                return;
            }
        }
        console.log("PASS recorder feedback");
        Qt.quit();
    }

    Component.onCompleted: Qt.callLater(run)
}
