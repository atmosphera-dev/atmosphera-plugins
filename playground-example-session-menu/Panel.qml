// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Commons
import qs.Services.Compositor
import qs.Services.UI
import qs.Widgets

Item {
  id: root
  required property var pluginApi
  property ShellScreen screen
  property rect panelWorkArea
  readonly property var theme: pluginApi.theme
  readonly property bool isPanelOpen: !!screen && pluginApi.panelOpenScreen === screen
  signal opened()
  signal closed()

  onIsPanelOpenChanged: {
    if (isPanelOpen)
      opened();
    else
      closed();
  }

  function close() {
    pluginApi.closePanel(screen);
  }

  readonly property bool largeButtonsStyle: Settings.data.sessionMenu.largeButtonsStyle || false
  readonly property bool largeButtonsLayout: Settings.data.sessionMenu.largeButtonsLayout || "grid"

  // Large buttons style is fullscreen — disable blur behind it
  readonly property bool blurEnabled: !largeButtonsStyle

  // Make panel background transparent for large buttons style
  readonly property color panelBackgroundColor: largeButtonsStyle ? "transparent" : root.theme.mSurface

  readonly property real contentPreferredWidth: largeButtonsStyle ? (screen?.width ?? 0) : Math.round(440 * root.theme.uiScaleRatio)
  readonly property real contentPreferredHeight: {
    if (largeButtonsStyle) {
      return screen?.height ?? 0;
    }
    var headerHeight = Settings.data.sessionMenu.showHeader ? root.theme.baseWidgetSize * 0.6 : 0;

    var dividerHeight = Settings.data.sessionMenu.showHeader ? root.theme.marginS : 0;
    var buttonHeight = root.theme.baseWidgetSize * 1.3 * root.theme.uiScaleRatio;
    var buttonSpacing = root.theme.marginS;
    var enabledCount = powerOptions.length;

    var headerSpacing = Settings.data.sessionMenu.showHeader ? root.theme.margin2L : 0;
    var baseHeight = (root.theme.marginL * 4) + headerHeight + dividerHeight + headerSpacing;
    var buttonsHeight = enabledCount > 0 ? (buttonHeight * enabledCount) + (buttonSpacing * (enabledCount - 1)) : 0;

    return Math.round(baseHeight + buttonsHeight);
  }

  // Positioning - large buttons style is always centered and fullscreen
  readonly property string panelPosition: Settings.data.sessionMenu.position

  readonly property bool panelAnchorHorizontalCenter: largeButtonsStyle || panelPosition === "center" || panelPosition.endsWith("_center")
  readonly property bool panelAnchorVerticalCenter: largeButtonsStyle || panelPosition === "center"
  readonly property bool panelAnchorLeft: !largeButtonsStyle && panelPosition !== "center" && panelPosition.endsWith("_left")
  readonly property bool panelAnchorRight: !largeButtonsStyle && panelPosition !== "center" && panelPosition.endsWith("_right")
  readonly property bool panelAnchorBottom: !largeButtonsStyle && panelPosition.startsWith("bottom_")
  readonly property bool panelAnchorTop: !largeButtonsStyle && panelPosition.startsWith("top_")

  // Timer properties
  readonly property int timerDuration: Settings.data.sessionMenu.countdownDuration
  property string pendingAction: ""
  property bool timerActive: false
  property int timeRemaining: 0

  // Navigation properties
  property int selectedIndex: -1
  property bool ignoreMouseHover: true // Transient flag, should always be true on init

  // Global mouse tracking for movement detection across delegates
  property real globalLastMouseX: 0
  property real globalLastMouseY: 0
  property bool globalMouseInitialized: false
  property bool mouseTrackingReady: false // Delay tracking until panel is settled

  Timer {
    id: mouseTrackingDelayTimer
    interval: root.theme.animationNormal + 50 // Wait for panel animation to complete + safety margin
    repeat: false
    onTriggered: {
      root.mouseTrackingReady = true;
      root.globalMouseInitialized = false; // Reset so we get fresh initial position
    }
  }

  // Action metadata mapping
  readonly property var actionMetadata: {
    "lock": {
      "title": I18n.tr("common.lock"),
      "isShutdown": false
    },
    "suspend": {
      "title": I18n.tr("common.suspend"),
      "isShutdown": false
    },
    "hibernate": {
      "title": I18n.tr("common.hibernate"),
      "isShutdown": false
    },
    "reboot": {
      "title": I18n.tr("common.reboot"),
      "isShutdown": false
    },
    "userspaceReboot": {
      "title": I18n.tr("common.userspace-reboot"),
      "isShutdown": false
    },
    "rebootToUefi": {
      "title": I18n.tr("common.reboot-to-uefi"),
      "isShutdown": false
    },
    "logout": {
      "title": I18n.tr("common.logout"),
      "isShutdown": false
    },
    "shutdown": {
      "title": I18n.tr("common.shutdown"),
      "isShutdown": true
    }
  }

  // Live QML binding bridge: resolves icon at read time, not capture time.
  // JS object literals evaluate Icon.* once — before plugin registration.
  // Delegates bind icon via this function instead, so the binding re-evaluates
  // naturally when IconRegistry.resolved updates.
  function _actionIcon(action) {
    switch (action) {
    case "lock":
      return Icon.lock;
    case "suspend":
      return Icon.suspend;
    case "hibernate":
      return Icon.hibernate;
    case "reboot":
      return Icon.reboot;
    case "userspaceReboot":
      return Icon.reboot;
    case "rebootToUefi":
      return Icon.reboot;
    case "logout":
      return Icon.logout;
    case "shutdown":
      return Icon.shutdown;
    }
  }

  // Build powerOptions from settings, filtering enabled ones and adding metadata
  // _powerOptionsVersion forces re-evaluation when settings change
  property int _powerOptionsVersion: 0
  property var powerOptions: {
    // Reference version to trigger re-evaluation
    void (_powerOptionsVersion);
    var options = [];
    var settingsOptions = Settings.data.sessionMenu.powerOptions || [];

    for (var i = 0; i < settingsOptions.length; i++) {
      var settingOption = settingsOptions[i];
      if (settingOption.enabled && actionMetadata[settingOption.action]) {
        var metadata = actionMetadata[settingOption.action];
        options.push({
                       "action": settingOption.action,
                       "title": metadata.title,
                       "isShutdown": metadata.isShutdown,
                       "countdownEnabled": settingOption.countdownEnabled !== undefined ? settingOption.countdownEnabled : true,
                       "command": settingOption.command || "",
                       "keybind": settingOption.keybind || ""
                     });
      }
    }

    return options;
  }

  Connections {
    target: Settings.data.sessionMenu
    function onPowerOptionsChanged() {
      root._powerOptionsVersion++;
    }
  }

  // Lifecycle handlers
  onOpened: {
    if (powerOptions.length > 0) {
      selectedIndex = -1;
      ignoreMouseHover = true;
      globalMouseInitialized = false;
      mouseTrackingReady = false;
      mouseTrackingDelayTimer.restart();
    } else {
      Logger.w("SessionMenu", "Trying to open an empty session menu");
      root.close();
    }
  }

  onClosed: {
    cancelTimer();
    selectedIndex = -1;
    ignoreMouseHover = true;
  }

  // Timer management
  function startTimer(action) {
    // Check if global countdown is disabled
    if (!Settings.data.sessionMenu.enableCountdown) {
      executeAction(action);
      return;
    }

    // Check per-item countdown setting
    var option = null;
    for (var i = 0; i < powerOptions.length; i++) {
      if (powerOptions[i].action === action) {
        option = powerOptions[i];
        break;
      }
    }

    // If this specific action has countdown disabled, execute immediately
    if (option && option.countdownEnabled === false) {
      executeAction(action);
      return;
    }

    if (timerActive && pendingAction === action) {
      // Second click - execute immediately
      executeAction(action);
      return;
    }

    pendingAction = action;
    timeRemaining = timerDuration;
    timerActive = true;
    countdownTimer.start();
  }

  function cancelTimer() {
    timerActive = false;
    pendingAction = "";
    timeRemaining = 0;
    countdownTimer.stop();
  }

  function executeAction(action) {
    // Stop timer but don't reset other properties yet
    countdownTimer.stop();

    // Use default behavior or custom command handled by CompositorService
    switch (action) {
    case "lock":
      CompositorService.lock();
      break;
    case "suspend":
      // Check if we should lock before suspending
      if (Settings.data.general.lockOnSuspend) {
        CompositorService.lockAndSuspend();
      } else {
        CompositorService.suspend();
      }
      break;
    case "hibernate":
      CompositorService.hibernate();
      break;
    case "reboot":
      CompositorService.reboot();
      break;
    case "userspaceReboot":
      CompositorService.userspaceReboot();
      break;
    case "rebootToUefi":
      CompositorService.rebootToUefi();
      break;
    case "logout":
      CompositorService.logout();
      break;
    case "shutdown":
      CompositorService.shutdown();
      break;
    }

    // Reset timer state and close panel
    cancelTimer();
    root.close();
  }

  // Navigation functions
  function selectNextWrapped() {
    if (powerOptions.length > 0) {
      if (selectedIndex < 0) {
        selectedIndex = 0;
      } else {
        selectedIndex = (selectedIndex + 1) % powerOptions.length;
      }
    }
  }

  function selectPreviousWrapped() {
    if (powerOptions.length > 0) {
      if (selectedIndex < 0) {
        selectedIndex = powerOptions.length - 1;
      } else {
        selectedIndex = (((selectedIndex - 1) % powerOptions.length) + powerOptions.length) % powerOptions.length;
      }
    }
  }

  function selectFirst() {
    if (powerOptions.length > 0) {
      selectedIndex = 0;
    } else {
      selectedIndex = -1;
    }
  }

  function selectLast() {
    if (powerOptions.length > 0) {
      selectedIndex = powerOptions.length - 1;
    } else {
      selectedIndex = -1;
    }
  }

  function getGridInfo() {
    let columns, rows;
    if (Settings.data.sessionMenu.largeButtonsLayout === "single-row") {
      columns = powerOptions.length;
      rows = 1;
    } else {
      columns = Math.min(3, Math.ceil(Math.sqrt(powerOptions.length)));
      rows = Math.ceil(powerOptions.length / columns);
    }

    return {
      columns,
      rows,
      currentRow: selectedIndex >= 0 ? Math.floor(selectedIndex / columns) : -1,
      currentCol: selectedIndex >= 0 ? selectedIndex % columns : -1,
      itemsInRow: row => Math.min(columns, powerOptions.length - row * columns)
    };
  }

  // Unified navigation function
  function navigateGrid(direction) {
    if (powerOptions.length === 0)
      return;

    const grid = getGridInfo();
    // If no selection, start at first item
    let newRow = grid.currentRow >= 0 ? grid.currentRow : 0;
    let newCol = grid.currentCol >= 0 ? grid.currentCol : 0;

    switch (direction) {
    case "left":
      newCol = newCol - 1 < 0 ? grid.itemsInRow(newRow) - 1 : newCol - 1;
      break;
    case "right":
      // We already moved to newCol to 0 if grid.currentCol was negative
      newCol = grid.currentCol < 0 ? newRow : newCol + 1 >= grid.itemsInRow(newRow) ? 0 : newCol + 1;
      break;
    case "up":
      newRow = newRow - 1 < 0 ? grid.rows - 1 : newRow - 1;
      break;
    case "down":
      // We already moved to newRow to 0 if grid.currentRow was negative
      newRow = grid.currentRow < 0 ? newRow : newRow + 1 >= grid.rows ? 0 : newRow + 1;
      break;
    }

    // For vertical movement, clamp column if row has fewer items
    if (direction === "up" || direction === "down") {
      const itemsInNewRow = grid.itemsInRow(newRow);
      newCol = Math.min(newCol, itemsInNewRow - 1);
    }

    const newIndex = newRow * grid.columns + newCol;
    if (newIndex < powerOptions.length) {
      selectedIndex = newIndex;
    }
  }

  function activate() {
    if (powerOptions.length > 0 && selectedIndex >= 0 && powerOptions[selectedIndex]) {
      const option = powerOptions[selectedIndex];
      startTimer(option.action);
    }
  }

  function checkKey(event, settingName) {
    return Keybinds.checkKey(event, settingName, Settings);
  }

  function handleUp() {
    if (largeButtonsStyle) {
      navigateGrid("up");
    } else {
      selectPreviousWrapped();
    }
  }

  function handleDown() {
    if (largeButtonsStyle) {
      navigateGrid("down");
    } else {
      selectNextWrapped();
    }
  }

  function handleLeft() {
    if (largeButtonsStyle) {
      navigateGrid("left");
    } else {
      selectPreviousWrapped();
    }
  }

  function handleRight() {
    if (largeButtonsStyle) {
      navigateGrid("right");
    } else {
      selectNextWrapped();
    }
  }

  function handleEnter() {
    activate();
  }

  function handleEscape() {
    if (timerActive) {
      cancelTimer();
    } else {
      root.close();
    }
  }

  function checkKeybind(event) {
    if (powerOptions.length === 0)
      return false;

    // Construct key string in the same format as the recorder
    // Ignore modifier keys by themselves
    if (event.key === Qt.Key_Control || event.key === Qt.Key_Shift || event.key === Qt.Key_Alt || event.key === Qt.Key_Meta) {
      return false;
    }

    const pressedKeybind = Keybinds.getKeybindString(event);
    if (!pressedKeybind)
      return false;

    for (var i = 0; i < powerOptions.length; i++) {
      const option = powerOptions[i];
      if (option.keybind === pressedKeybind) {
        selectedIndex = i;
        startTimer(option.action);
        return true;
      }
    }
    return false;
  }

  // Countdown timer
  Timer {
    id: countdownTimer
    interval: 100
    repeat: true
    onTriggered: {
      timeRemaining -= interval;
      if (timeRemaining <= 0) {
        executeAction(pendingAction);
      }
    }
  }

  Rectangle {
    id: panelContent
    anchors.fill: parent
    color: "transparent"
    NInputGuard {
      target: panelContent
      focusOnActivation: true
    }
    focus: true

    // For large buttons style, use full screen dimensions

    // Focus management
    Connections {
      target: root
      function onOpened() {
        Qt.callLater(() => {
          panelContent.forceActiveFocus();
        });
      }
    }

    Keys.onPressed: event => {
      // Check custom entry keybinds first
      if (root.checkKeybind(event)) {
        event.accepted = true;
        return;
      }

      // Check global navigation keybinds
      if (checkKey(event, 'up')) {
        handleUp();
        event.accepted = true;
        return;
      }
      if (checkKey(event, 'down')) {
        handleDown();
        event.accepted = true;
        return;
      }
      if (checkKey(event, 'left')) {
        handleLeft();
        event.accepted = true;
        return;
      }
      if (checkKey(event, 'right')) {
        handleRight();
        event.accepted = true;
        return;
      }
      if (checkKey(event, 'enter')) {
        handleEnter();
        event.accepted = true;
        return;
      }
      if (checkKey(event, 'escape')) {
        handleEscape();
        event.accepted = true;
        return;
      }

      // Block default keys if they weren't matched above
      // This prevents 'Up' from working if rebinned to something else
      if (event.key === Qt.Key_Up || event.key === Qt.Key_Down || event.key === Qt.Key_Left || event.key === Qt.Key_Right || event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Escape) {
        event.accepted = true;
        return;
      }
    }

    HoverHandler {
      id: globalHoverHandler

      onPointChanged: {
        if (!root.mouseTrackingReady) {
          return;
        }

        if (!root.globalMouseInitialized) {
          root.globalLastMouseX = point.position.x;
          root.globalLastMouseY = point.position.y;
          root.globalMouseInitialized = true;
          return;
        }

        const deltaX = Math.abs(point.position.x - root.globalLastMouseX);
        const deltaY = Math.abs(point.position.y - root.globalLastMouseY);
        if (deltaX + deltaY >= 5) {
          root.ignoreMouseHover = false;
          root.globalLastMouseX = point.position.x;
          root.globalLastMouseY = point.position.y;
        }
      }
    }

    // Timer text for large buttons style, positioned absolutely with background
    Rectangle {
      id: timerTextContainer
      visible: largeButtonsStyle && timerActive
      anchors.bottom: largeButtonsContainer.top
      anchors.horizontalCenter: largeButtonsContainer.horizontalCenter
      anchors.bottomMargin: root.theme.marginM
      width: timerText.width + root.theme.margin2XL
      height: timerText.height + root.theme.margin2L
      radius: root.theme.radiusM
      color: root.theme.mSurfaceVariant
      border.color: root.theme.mOutline
      border.width: root.theme.borderS
      z: 1000

      NText {
        id: timerText
        anchors.centerIn: parent
        text: I18n.tr("session-menu.action-in-seconds", {
                        "action": root.actionMetadata[pendingAction] ? root.actionMetadata[pendingAction].title : "",
                        "seconds": Math.ceil(timeRemaining / 1000)
                      })
        font.weight: root.theme.fontWeightBold
        pointSize: root.theme.fontSizeL
        color: root.theme.mOnSurfaceVariant
      }
    }

    // Large buttons style layout container
    ColumnLayout {
      id: largeButtonsContainer
      visible: largeButtonsStyle
      anchors.centerIn: parent

      // Large buttons style layout (grid)
      GridLayout {
        id: largeButtonsGrid
        Layout.alignment: Qt.AlignHCenter
        columns: Settings.data.sessionMenu.largeButtonsLayout === "single-row" ? powerOptions.length : Math.min(3, Math.ceil(Math.sqrt(powerOptions.length)))
        rowSpacing: root.theme.marginXL
        columnSpacing: root.theme.marginXL
        width: columns * 200 * root.theme.uiScaleRatio + (columns - 1) * root.theme.marginXL
        height: Math.ceil(powerOptions.length / columns) * 200 * root.theme.uiScaleRatio + (Math.ceil(powerOptions.length / columns) - 1) * root.theme.marginXL

        Repeater {
          model: powerOptions
          delegate: LargeButton {
            Layout.preferredWidth: Math.round(200 * root.theme.uiScaleRatio)
            Layout.preferredHeight: Math.round(200 * root.theme.uiScaleRatio)
            icon: root._actionIcon(modelData.action)
            title: modelData.title
            isShutdown: modelData.isShutdown || false
            isSelected: index === selectedIndex
            number: index + 1
            buttonIndex: index
            onClicked: {
              selectedIndex = index;
              startTimer(modelData.action);
            }
            pending: timerActive && pendingAction === modelData.action
            keybind: modelData.keybind || ""
          }
        }
      }
    }

    // Normal style layout
    NBox {
      visible: !largeButtonsStyle
      anchors.fill: parent
      anchors.margins: root.theme.marginL
      color: root.theme.mSurfaceVariant

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.theme.marginL
        spacing: root.theme.marginL

        // Header with title and close button
        RowLayout {
          visible: Settings.data.sessionMenu.showHeader
          Layout.fillWidth: true
          Layout.preferredHeight: root.theme.baseWidgetSize * 0.6

          NText {
            text: timerActive ? I18n.tr("session-menu.action-in-seconds", {
                                          "action": root.actionMetadata[pendingAction] ? root.actionMetadata[pendingAction].title : "",
                                          "seconds": Math.ceil(timeRemaining / 1000)
                                        }) : I18n.tr("session-menu.title")
            font.weight: root.theme.fontWeightBold
            pointSize: root.theme.fontSizeL
            color: timerActive ? root.theme.mPrimary : root.theme.mOnSurface
            Layout.alignment: Qt.AlignVCenter
            verticalAlignment: Text.AlignVCenter
          }

          Item {
            Layout.fillWidth: true
          }

          AtmoIconButton {
            icon: timerActive ? "stop" : "close"
            tooltipText: timerActive ? I18n.tr("session-menu.cancel-timer") : I18n.tr("common.close")
            Layout.alignment: Qt.AlignVCenter
            baseSize: root.theme.baseWidgetSize * 0.7
            colorBg: timerActive ? Qt.alpha(root.theme.mError, 0.08) : "transparent"
            colorFg: timerActive ? root.theme.mError : root.theme.mOnSurface
            onClicked: {
              if (timerActive) {
                cancelTimer();
              } else {
                cancelTimer();
                root.close();
              }
            }
          }
        }

        NDivider {
          visible: Settings.data.sessionMenu.showHeader
          Layout.fillWidth: true
        }

        // Power options
        ColumnLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginS

          Repeater {
            model: powerOptions
            delegate: PowerButton {
              Layout.fillWidth: true
              icon: root._actionIcon(modelData.action)
              title: modelData.title
              isShutdown: modelData.isShutdown || false
              isSelected: index === selectedIndex
              number: index + 1
              buttonIndex: index
              onClicked: {
                selectedIndex = index;
                startTimer(modelData.action);
              }
              pending: timerActive && pendingAction === modelData.action
              keybind: modelData.keybind || ""
            }
          }
        }
      }
    }

    // Background MouseArea for large buttons style - closes panel when clicking outside buttons
    MouseArea {
      visible: largeButtonsStyle
      anchors.fill: parent
      z: -1
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      onClicked: mouse => {
        // Only close if not clicking on a button
        // The buttons are above this MouseArea, so clicks on them won't reach here
        if (timerActive) {
          // Cancel countdown if active
          cancelTimer();
        } else {
          root.close();
        }
      }
    }
  }

  // Custom power button component
  component PowerButton: Rectangle {
    id: buttonRoot

    property var icon: undefined
    property string title: ""
    property bool pending: false
    property bool isShutdown: false
    property bool isSelected: false
    property int number: 0
    property string keybind: ""
    property int buttonIndex: -1

    // Effective hover state that respects ignoreMouseHover
    readonly property bool effectiveHover: !root.ignoreMouseHover && mouseArea.containsMouse

    signal clicked

    height: root.theme.baseWidgetSize * 1.3 * root.theme.uiScaleRatio
    radius: root.theme.radiusS
    color: {
      if (pending) {
        return Qt.alpha(root.theme.mPrimary, 0.08);
      }
      if (isSelected || effectiveHover) {
        return root.theme.mHover;
      }
      return "transparent";
    }

    border.width: pending ? Math.max(root.theme.borderM) : 0
    border.color: pending ? root.theme.mPrimary : root.theme.mOutline

    Behavior on color {
      ColorAnimation {
        duration: root.theme.animationFast
        easing.type: Easing.OutCirc
      }
    }

    Item {
      id: contentItem
      anchors.fill: parent
      anchors.margins: root.theme.marginM

      // Icon on the left
      AtmoIcon {
        id: iconElement
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        icon: buttonRoot.icon
        color: {
          if (buttonRoot.pending)
            return root.theme.mPrimary;
          if (buttonRoot.isShutdown && !buttonRoot.isSelected && !buttonRoot.effectiveHover)
            return root.theme.mError;
          if (buttonRoot.isSelected || buttonRoot.effectiveHover)
            return root.theme.mOnHover;
          return root.theme.mOnSurface;
        }
        pointSize: root.theme.fontSizeXXL
        width: root.theme.baseWidgetSize * 0.5
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter

        Behavior on color {
          ColorAnimation {
            duration: root.theme.animationFast
            easing.type: Easing.OutCirc
          }
        }
      }

      // Keybind indicator and countdown text at far right
      Item {
        id: indicatorGroup
        width: (countdownText.visible ? countdownText.width + root.theme.marginXS : 0) + numberIndicatorRect.width
        height: numberIndicatorRect.height
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: parent.right
        z: 20

        // Countdown as plain text (left of keybind)
        NText {
          id: countdownText
          visible: !Settings.data.sessionMenu.showHeader && buttonRoot.pending && timerActive && pendingAction === modelData.action
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: Math.ceil(timeRemaining / 1000)
          pointSize: root.theme.fontSizeS
          color: root.theme.mPrimary
          font.weight: root.theme.fontWeightBold
        }

        // Keybind indicator
        Rectangle {
          id: numberIndicatorRect
          anchors.left: countdownText.visible ? countdownText.right : parent.left
          anchors.leftMargin: countdownText.visible ? root.theme.marginXS : 0
          anchors.verticalCenter: parent.verticalCenter
          width: labelText.implicitWidth + root.theme.margin2M
          height: labelText.height + root.theme.margin2XS
          radius: Math.min(root.theme.radiusM, height / 2)
          color: (buttonRoot.isSelected || buttonRoot.effectiveHover) ? root.theme.mOnPrimary : root.theme.mSurface
          border.width: root.theme.borderS
          border.color: (buttonRoot.isSelected || buttonRoot.effectiveHover) ? root.theme.mOnPrimary : root.theme.mOutline
          visible: Settings.data.sessionMenu.showKeybinds && (buttonRoot.keybind !== "") && !buttonRoot.pending

          NText {
            id: labelText
            anchors.centerIn: parent
            text: buttonRoot.keybind
            pointSize: root.theme.fontSizeXS
            color: (buttonRoot.isSelected || buttonRoot.effectiveHover) ? root.theme.mPrimary : root.theme.mOnSurface

            Behavior on color {
              ColorAnimation {
                duration: root.theme.animationFast
                easing.type: Easing.OutCirc
              }
            }
          }
        }
      }

      // Text content in the middle
      ColumnLayout {
        anchors.left: iconElement.right
        anchors.right: indicatorGroup.left
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: root.theme.marginL
        anchors.rightMargin: root.theme.marginM
        spacing: 0

        NText {
          text: buttonRoot.title
          font.weight: root.theme.fontWeightMedium
          pointSize: root.theme.fontSizeM
          color: {
            if (buttonRoot.pending)
              return root.theme.mPrimary;
            if (buttonRoot.isShutdown && !buttonRoot.isSelected && !buttonRoot.effectiveHover)
              return root.theme.mError;
            if (buttonRoot.isSelected || buttonRoot.effectiveHover)
              return root.theme.mOnHover;
            return root.theme.mOnSurface;
          }

          Behavior on color {
            ColorAnimation {
              duration: root.theme.animationFast
              easing.type: Easing.OutCirc
            }
          }
        }
      }
    }

    MouseArea {
      id: mouseArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor

      onEntered: {
        if (!root.ignoreMouseHover) {
          selectedIndex = buttonRoot.buttonIndex;
        }
      }

      onExited: {
        if (!root.ignoreMouseHover && selectedIndex === buttonRoot.buttonIndex) {
          selectedIndex = -1;
        }
      }

      onClicked: buttonRoot.clicked()
    }
  }

  // Large buttons style button component
  component LargeButton: Rectangle {
    id: largeButtonRoot

    property var icon: undefined
    property string title: ""
    property bool pending: false
    property bool isShutdown: false
    property bool isSelected: false
    property int number: 0
    property string keybind: ""
    property int buttonIndex: -1

    // Effective hover state that respects ignoreMouseHover
    readonly property bool effectiveHover: !root.ignoreMouseHover && mouseArea.containsMouse
    readonly property real hoveredScale: 1.05

    signal clicked

    property real hoverScale: (isSelected || effectiveHover) ? hoveredScale : 1.0

    radius: root.theme.radiusL
    color: {
      if (pending) {
        return Qt.alpha(root.theme.mPrimary, 1.0);
      }
      if (isSelected || effectiveHover) {
        return Qt.alpha(root.theme.mPrimary, 1.0);
      }
      return Qt.alpha(root.theme.mSurface, root.theme.effectiveSessionMenuOpacity);
    }

    border.width: root.theme.borderS
    border.color: root.theme.mOutline

    // Always enable layer to fix nvidia bug, render at 2x size to avoid blur when scaling up
    layer.enabled: true
    layer.smooth: true
    layer.textureSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))

    // Scale transform for hover effect
    transform: Scale {
      origin.x: largeButtonRoot.width / 2
      origin.y: largeButtonRoot.height / 2
      xScale: hoverScale
      yScale: hoverScale
    }

    Behavior on color {
      ColorAnimation {
        duration: root.theme.animationFast
        easing.type: Easing.OutCirc
      }
    }

    Behavior on border.width {
      NumberAnimation {
        duration: root.theme.animationFast
        easing.type: Easing.OutCirc
      }
    }

    Behavior on hoverScale {
      NumberAnimation {
        duration: root.theme.animationNormal
        easing.type: Easing.OutBack
        easing.overshoot: 0.5
      }
    }

    ColumnLayout {
      anchors.centerIn: parent
      anchors.margins: root.theme.marginL
      spacing: root.theme.marginM

      // Large icon with scale animation
      AtmoIcon {
        id: iconElement
        Layout.alignment: Qt.AlignHCenter
        icon: largeButtonRoot.icon
        color: {
          if (largeButtonRoot.pending)
            return root.theme.mOnPrimary;
          if (largeButtonRoot.isShutdown && !largeButtonRoot.isSelected && !largeButtonRoot.effectiveHover)
            return root.theme.mError;
          if (largeButtonRoot.isSelected || largeButtonRoot.effectiveHover)
            return root.theme.mOnPrimary;
          return root.theme.mOnSurface;
        }
        pointSize: root.theme.fontSizeXXXL * 2.25
        width: 90 * root.theme.uiScaleRatio
        height: 90 * root.theme.uiScaleRatio
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter

        readonly property real hoveredIconScale: 1.15
        property real iconScale: (largeButtonRoot.isSelected || largeButtonRoot.effectiveHover) ? hoveredIconScale : 1.0

        // Always enable layer to fix nvidia bug, render at 2x size to avoid blur when scaling up
        layer.enabled: true
        layer.smooth: true
        layer.textureSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))

        transform: Scale {
          origin.x: iconElement.width / 2
          origin.y: iconElement.height / 2
          xScale: iconElement.iconScale
          yScale: iconElement.iconScale
        }

        Behavior on color {
          ColorAnimation {
            duration: root.theme.animationFast
            easing.type: Easing.OutCirc
          }
        }

        Behavior on iconScale {
          NumberAnimation {
            duration: root.theme.animationNormal
            easing.type: Easing.OutBack
            easing.overshoot: 0.6
          }
        }
      }

      // Title text
      NText {
        Layout.alignment: Qt.AlignHCenter
        text: largeButtonRoot.title
        font.weight: root.theme.fontWeightMedium
        pointSize: root.theme.fontSizeL
        color: {
          if (largeButtonRoot.pending)
            return root.theme.mOnPrimary;
          if (largeButtonRoot.isShutdown && !largeButtonRoot.isSelected && !largeButtonRoot.effectiveHover)
            return root.theme.mError;
          if (largeButtonRoot.isSelected || largeButtonRoot.effectiveHover)
            return root.theme.mOnPrimary;
          return root.theme.mOnSurface;
        }

        Behavior on color {
          ColorAnimation {
            duration: root.theme.animationFast
            easing.type: Easing.OutCirc
          }
        }
      }
    }

    // Keybind/Number indicator in top-right corner
    Rectangle {
      anchors.top: parent.top
      anchors.right: parent.right
      anchors.margins: root.theme.marginM
      width: largeNumberText.implicitWidth + root.theme.margin2M
      height: largeNumberText.implicitHeight + root.theme.margin2XS
      radius: Math.min(root.theme.radiusM, height / 2)
      color: (largeButtonRoot.isSelected || largeButtonRoot.effectiveHover) ? root.theme.mOnPrimary : Qt.alpha(root.theme.mSurfaceVariant, 0.7)
      border.width: root.theme.borderS
      border.color: (largeButtonRoot.isSelected || largeButtonRoot.effectiveHover) ? root.theme.mOnPrimary : root.theme.mOutline
      visible: Settings.data.sessionMenu.showKeybinds && (largeButtonRoot.keybind !== "") && !largeButtonRoot.pending
      z: 10

      NText {
        id: largeNumberText
        anchors.centerIn: parent
        text: largeButtonRoot.keybind
        pointSize: root.theme.fontSizeS
        color: {
          if (largeButtonRoot.isSelected || largeButtonRoot.effectiveHover)
            return root.theme.mPrimary;
          return root.theme.mOnSurfaceVariant;
        }

        Behavior on color {
          ColorAnimation {
            duration: root.theme.animationFast
            easing.type: Easing.OutCirc
          }
        }
      }
    }

    MouseArea {
      id: mouseArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor

      onEntered: {
        if (!root.ignoreMouseHover) {
          selectedIndex = largeButtonRoot.buttonIndex;
        }
      }

      onExited: {
        if (!root.ignoreMouseHover && selectedIndex === largeButtonRoot.buttonIndex) {
          selectedIndex = -1;
        }
      }

      onClicked: largeButtonRoot.clicked()
    }
  }
}
