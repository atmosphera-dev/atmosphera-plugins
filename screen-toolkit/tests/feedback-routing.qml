import QtQuick
import Quickshell
import "../utils/Feedback.js" as Feedback

ShellRoot {
    id: fixture
    property var calls: []
    property bool accept: true
    property var api: ({ showToast: (...args) => { fixture.calls.push(args); return fixture.accept } })

    function run(): void {
        const item = { visible: true };
        const replacement = { visible: true };
        const options = { kind: "notice", title: "Saved" };
        const policy = {};
        const admitted = { item: item, generation: 1, policy: policy };
        fixture.accept = false;
        const refused = Feedback.showCompletion(api, item, true, options);
        fixture.accept = true;
        Feedback.showViewCompletion(api, admitted, true, 1, item, policy, options);
        Feedback.showViewCompletion(api, admitted, true, 2, item, policy, options);
        Feedback.showViewCompletion(api, admitted, true, 1, replacement, policy, options);
        Feedback.showViewCompletion(api, admitted, true, 1, item, {}, options);
        item.visible = false;
        Feedback.showCompletion(api, item, true, options);
        const missing = Feedback.showCompletion(null, item, true, options);
        if (refused || missing || calls.length !== 6 || calls[0][0] !== item || calls[1][0] !== item
            || calls[0][1] !== options || calls[1][1] !== options
            || !calls.slice(2).every(args => args.length === 1 && args[0] === options)) {
            console.error("unexpected detached completion routing");
            Qt.exit(1);
            return;
        }
        console.log("PASS Screen Toolkit feedback");
        Qt.quit();
    }

    Component.onCompleted: Qt.callLater(run)
}
