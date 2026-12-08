// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Widgets

Item {
  id: root
  required property var pluginApi
  readonly property var widgetSettings: pluginApi.pluginSettings ?? ({})

  // A placed settings object stays the same when its fields change.
  readonly property string onClickedCommand: widgetSettings.onClicked || ""
  readonly property string onRightClickedCommand: widgetSettings.onRightClicked || ""
  readonly property string onMiddleClickedCommand: widgetSettings.onMiddleClicked || ""
  readonly property string generalTooltipText: widgetSettings.generalTooltipText || ""
  readonly property bool showExecTooltip: widgetSettings.showExecTooltip ?? true
  readonly property bool _hasCustomTooltip: generalTooltipText.trim() !== ""
  readonly property string _defaultIcon: widgetSettings.icon || "heart"
  readonly property bool enableOnStateLogic: widgetSettings.enableOnStateLogic ?? false
  readonly property var _parsedStateChecks: _parseStateChecks(widgetSettings.stateChecksJson || "[]")

  property var _stateRun: null
  property bool _isHot: false
  property string _activeStateIcon: ""

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Component.onCompleted: updateState()
  onEnableOnStateLogicChanged: Qt.callLater(root.updateState)
  on_ParsedStateChecksChanged: Qt.callLater(root.updateState)

  function _parseStateChecks(json) {
    try {
      const checks = JSON.parse(json);
      return Array.isArray(checks) ? checks : [];
    } catch (e) {
      Logger.e("CustomButton", "Failed to parse stateChecksJson:", e.message);
      return [];
    }
  }

  Process {
    id: stateCheckProcessExecutor
    property var run: null
    property var check: null
    command: stateCheckProcessExecutor.check ? ["sh", "-lc", stateCheckProcessExecutor.check.command] : []
    onExited: function (exitCode) {
      const finishedRun = run;
      const finishedCheck = check;
      run = null;
      check = null;
      // Do not publish a result for settings that have since changed.
      if (exitCode === 0 && finishedRun === root._stateRun && root.enableOnStateLogic && finishedRun?.checks === root._parsedStateChecks) {
        root._isHot = true;
        root._activeStateIcon = finishedCheck.icon || "";
        root._stateRun = null;
      }
      Qt.callLater(root._checkNextState);
    }
  }

  Timer {
    id: stateUpdateTimer
    interval: 200
    onTriggered: {
      root._stateRun = { checks: root._parsedStateChecks, next: 0 };
      root._checkNextState();
    }
  }

  function _checkNextState() {
    const run = _stateRun;
    if (stateCheckProcessExecutor.run || !run || !enableOnStateLogic || run.checks !== _parsedStateChecks)
      return;
    while (run.next < run.checks.length) {
      const check = run.checks[run.next++];
      if (!check?.command)
        continue;
      stateCheckProcessExecutor.run = run;
      stateCheckProcessExecutor.check = check;
      stateCheckProcessExecutor.running = true;
      return;
    }
    _stateRun = null;
    _isHot = false;
    _activeStateIcon = "";
  }

  function updateState() {
    _stateRun = null;
    if (!enableOnStateLogic || _parsedStateChecks.length === 0) {
      stateUpdateTimer.stop();
      _isHot = false;
      _activeStateIcon = "";
      return;
    }
    stateUpdateTimer.restart();
  }

  function _buildTooltipText() {
    // Build tooltip based on settings
    let tooltip = "";

    // If user set custom text, always show it
    // If no custom text and showExecTooltip is off, show i18n default
    if (_hasCustomTooltip) {
      tooltip = generalTooltipText;
    } else if (!showExecTooltip) {
      tooltip = I18n.tr("bar.custom-button.default-tooltip");
    }

    // Add command details if enabled
    if (showExecTooltip) {
      if (onClickedCommand) {
        tooltip += (tooltip ? "\n" : "") + I18n.tr("bar.custom-button.left-click-label") + `: ${onClickedCommand}`;
      }
      if (onRightClickedCommand) {
        tooltip += (tooltip ? "\n" : "") + I18n.tr("bar.custom-button.right-click-label") + `: ${onRightClickedCommand}`;
      }
      if (onMiddleClickedCommand) {
        tooltip += (tooltip ? "\n" : "") + I18n.tr("bar.custom-button.middle-click-label") + `: ${onMiddleClickedCommand}`;
      }
    }

    return tooltip;
  }

  AtmoIconButtonHot {
    id: button
    tooltipApi: root.pluginApi
    icon: root._activeStateIcon || root._defaultIcon
    hot: root._isHot
    tooltipText: root._buildTooltipText()
    onClicked: {
      if (root.onClickedCommand) {
        Quickshell.execDetached(["sh", "-lc", root.onClickedCommand]);
        root.updateState();
      }
    }
    onRightClicked: {
      if (root.onRightClickedCommand) {
        Quickshell.execDetached(["sh", "-lc", root.onRightClickedCommand]);
        root.updateState();
      }
    }
    onMiddleClicked: {
      if (root.onMiddleClickedCommand) {
        Quickshell.execDetached(["sh", "-lc", root.onMiddleClickedCommand]);
        root.updateState();
      }
    }
  }
}
