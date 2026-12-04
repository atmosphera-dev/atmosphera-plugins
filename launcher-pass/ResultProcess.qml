import QtQuick
import Quickshell.Io

Process {
  property var _nextAction: null
  property var _runningResult: null

  function runResult(options, completed) {
    _nextAction = { options, completed }
    if (running) {
      // Retire the old callback before terminating its child, even if that
      // child has not emitted started yet. Start the replacement on exit.
      _runningResult = null
      running = false
    } else {
      startResult()
    }
  }

  function startResult() {
    if (running || !_nextAction) return
    const action = _nextAction
    _nextAction = null
    _runningResult = action.completed
    exec(action.options)
  }

  onRunningChanged: {
    if (running) return
    _runningResult = null
    if (_nextAction) Qt.callLater(startResult)
  }
  onExited: function(exitCode, exitStatus) {
    const completed = _runningResult
    _runningResult = null
    if (exitCode === 0) completed?.()
  }
}
