import QtQuick
import Quickshell
import ".." as Habitica

ShellRoot {
    id: fixture
    property var events: []
    property var scoreOwner: null
    property bool requestRunning: false

    function claimScore(candidate): bool {
        if (!candidate.active || !candidate.client.current || (fixture.scoreOwner && fixture.scoreOwner !== candidate))
            return false;
        fixture.scoreOwner = candidate;
        return true;
    }

    function releaseScore(candidate): void {
        if (fixture.scoreOwner !== candidate)
            return;
        fixture.scoreOwner = null;
        fixture.events.push("release");
    }

    function completeScoreRequest(): void {
        fixture.requestRunning = false;
        worker.handleApiResponse("score", '{"success":true}', 0);
    }

    Habitica.HabiticaQueryWorker {
        id: worker
        configuration: ({ userId: "", apiToken: "", refreshInterval: 0 })
        client: ({ current: true })
        observation: ({ claimScore: fixture.claimScore, releaseScore: fixture.releaseScore, cacheFor: () => null })
        pluginApi: ({ tr: key => key })
        function runRequest(kind, method, path, body) {
            if (!worker.active || !worker.client.current || !worker.isConfigured || fixture.requestRunning)
                return false;
            fixture.requestRunning = true;
            fixture.events.push(kind + ":" + path);
            return true;
        }
        // Observe refresh scheduling without dispatching a second request.
        function scheduleRequest(kind, method, path) { fixture.events.push("next:" + kind); }
    }

    function run(): void {
        // Do not admit the worker's automatic startup fetch before this probe.
        worker.configuration = ({ userId: "fixture", apiToken: "fixture", refreshInterval: 0 });
        worker.scoreTask("one", "up", toast => fixture.events.push(toast.title));
        worker.scoreTask("two", "up", () => fixture.events.push("replaced"));
        fixture.completeScoreRequest();
        worker.scoreTask("three", "up", () => fixture.events.push("stale"));
        worker.active = false;
        fixture.completeScoreRequest();
        if (fixture.events.join("|") !== "score:/tasks/one/score/up|release|toast.taskScored|next:user|score:/tasks/three/score/up|release") {
            console.error("unexpected score delivery order", fixture.events.join("|"));
            Qt.exit(1);
            return;
        }
        console.log("PASS Habitica feedback");
        Qt.quit();
    }

    Component.onCompleted: Qt.callLater(run)
}
