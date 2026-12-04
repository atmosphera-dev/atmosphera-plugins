import QtQuick
import Quickshell
import ".." as Translator

ShellRoot {
    Translator.Main { id: translator }

    function run(): void {
        const text = "  Hola, mundo!\n";
        const cases = [["", "", ">translate "], ["  ", text, ">translate " + text],
                       ["Spanish", text, ">translate es " + text], ["X-Test", "", ">translate x-test "]];
        for (const [language, input, expected] of cases) {
            const actual = translator.translationQuery(language, input);
            if (actual !== expected) {
                console.error("unexpected translator seed", language, JSON.stringify(actual));
                Qt.exit(1);
                return;
            }
        }
        console.log("PASS translator query");
        Qt.quit();
    }

    Component.onCompleted: Qt.callLater(run)
}
