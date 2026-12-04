import QtQuick
import Quickshell
import ".." as Recorder

// Run with a gpu-screen-recorder availability shim and a pidof shim that fails
// the portal check. No capture process should be reached.
ShellRoot {
    id: fixture
    property bool admit: false
    property bool current: true
    property bool released: false
    property var ready: null
    property var origin: null
    property var trace: []
    readonly property var context: ({ current: () => fixture.current, settingsView: ({}) })

    Recorder.Main {
        id: recorder
        pluginApi: ({ tr: key => key, settingsContext: fixture.context, prepareCapture: callback => {
            fixture.ready = callback;
            fixture.origin = recorder;
            return fixture.admit;
        }, showToast: toast => {
            if (toast.title !== "messages.no-portals") return;
            if (!fixture.released) return fixture.fail("portal ran before admission");
            console.log("PASS recorder capture handoff");
            Qt.quit();
        } })
        onIsAvailableChanged: if (isAvailable) Qt.callLater(fixture.run)
    }

    Recorder.BarWidget {
        id: bar
        pluginApi: ({ mainInstance: recorder, settingsContext: fixture.context, layoutFor: () => null,
            prepareCapture: (item, callback) => {
                fixture.origin = item;
                fixture.ready = callback;
                return fixture.admit;
            }, requestShellPanel: (item, destination, options) => {
                fixture.trace.push([item, destination, options.action, recorder.isPending, recorder.isRecording]);
            } })
    }

    Recorder.ControlCenterWidget {
        id: center
        pluginApi: bar.pluginApi
    }

    function fail(message): void {
        console.error(message);
        Qt.exit(1);
    }

    function run(): void {
        recorder.startRecording();
        if (origin !== recorder || recorder.isPending) return fail("Main denial did not clear pending");
        bar.toggleRecording();
        if (origin !== bar || recorder.isPending || trace.length) return fail("bar denial closed the control center");

        admit = true;
        bar.toggleRecording();
        if (!recorder.isPending) return fail("bar capture did not wait");
        const oldReady = ready;
        bar.toggleRecording();
        const row = trace[0];
        if (trace.length !== 1 || row[0] !== bar || row[1] !== "controlCenter" || row[2] !== "close" || row[3] || row[4])
            return fail("control center did not close after stop");

        recorder.startRecording(context, center.prepareCapture);
        if (origin !== center || !recorder.isPending) return fail("control-center capture used the wrong origin");
        oldReady(false);
        if (!recorder.isPending) return fail("stale callback cancelled the next capture");
        ready(false);
        if (recorder.isPending) return fail("asynchronous refusal did not clear pending");

        recorder.startRecording();
        current = false;
        ready(true);
        if (recorder.isPending) return fail("stale settings context admitted capture");
        current = true;
        recorder.startRecording();
        if (!recorder.isPending) return fail("IPC capture did not wait");
        released = true;
        ready(true);
    }
}
