import QtQuick
import Quickshell.Io

Process {
  id: job

  required property var finish
  property var input: null
  property bool settled: false

  clearEnvironment: true
  stdinEnabled: input !== null
  stdout: StdioCollector { id: output }
  stderr: StdioCollector { id: errors }

  function settle(code, error) {
    if (settled)
      return;
    settled = true;
    finish({code: code, text: output.text, error: error});
    destroy();
  }

  onStarted: {
    if (input !== null) {
      write(input);
      stdinEnabled = false;
    }
  }
  onExited: (code, status) => settle(status === 0 ? code : -1, errors.text.trim())
  onRunningChanged: {
    // Quickshell reports FailedToStart by changing running, without exited.
    if (!running && !settled)
      settle(-1, command[0] + " could not start");
  }
}
