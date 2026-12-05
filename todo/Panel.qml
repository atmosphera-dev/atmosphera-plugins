pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  component TodoDragItem: Item {
    property bool dragging: false
    property int dragStartIndex: -1
    property int dragTargetIndex: -1
  }

  property var pluginApi: null
  readonly property var geometryPlaceholder: panelContainer
  property real contentPreferredWidth: 700 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 500 * root.theme.uiScaleRatio
  readonly property bool allowAttach: true
  anchors.fill: parent
  property ListModel filteredTodosModel: ListModel {}
  property bool showCompleted: false
  property var rawTodos: []
  property int currentPageId: 0
  property bool showEmptyState: false
  property bool detailsEditMode: false

  // Reference to Main.qml instance for centralized data management
  readonly property var mainInstance: pluginApi?.mainInstance

  // Define a function to schedule reloading of todos
  function scheduleReload() {
    Qt.callLater(loadTodos);
  }

  // Bind rawTodos, showCompleted, and currentPageId to plugin settings
  Binding {
    target: root
    property: "rawTodos"
    value: pluginApi?.pluginSettings?.todos || []
  }

  Binding {
    target: root
    property: "showCompleted"
    value: pluginApi?.pluginSettings?.showCompleted !== undefined ? pluginApi.pluginSettings.showCompleted : pluginApi?.manifest?.metadata?.defaultSettings?.showCompleted || false
  }

  Binding {
    target: root
    property: "currentPageId"
    value: pluginApi?.pluginSettings?.current_page_id || 0
  }

  Component.onCompleted: {
    if (pluginApi) {
      Logger.i("Todo", "Panel initialized");
    }
  }

  onPluginApiChanged: {
    if (pluginApi) {
      loadTodos();
    }
  }

  // Listen for changes that affect the todo list display
  onRawTodosChanged: scheduleReload()
  onCurrentPageIdChanged: scheduleReload()
  onShowCompletedChanged: scheduleReload()

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      anchors {
        fill: parent
        margins: root.theme.marginM
      }
      spacing: root.theme.marginL

      Rectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true
        color: root.theme.mSurfaceVariant
        radius: root.theme.radiusL

        ColumnLayout {
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM

          RowLayout {
            spacing: root.theme.marginM

            AtmoIcon {
              icon: "clipboard-check"
              pointSize: root.theme.fontSizeXL
            }

            NText {
              text: pluginApi?.tr("panel.header.title")
              font.pointSize: root.theme.fontSizeL
              font.weight: Font.Medium
              color: root.theme.mOnSurface
            }

            Item {
              Layout.fillWidth: true
            }

            NButton {
              text: pluginApi?.tr("panel.header.export_button")
              icon: "download"
              fontSize: root.theme.fontSizeS
              onClicked: {
                if (mainInstance) {
                  mainInstance.doExportTodos(pluginApi.settingsContext);
                }
              }
            }

            NButton {
              enabled: (pluginApi.pluginSettings.completedCount > 0)
              text: pluginApi?.tr("panel.header.clear_completed_button")
              icon: "trash"
              fontSize: root.theme.fontSizeS
              onClicked: {
                clearCompletedTodos();
              }
            }
          }

          // Page selector using tab components
          NTabBar {
            id: tabBar
            Layout.fillWidth: true
            Layout.topMargin: root.theme.marginS
            distributeEvenly: true
            currentIndex: currentPageIndex

            // Track current page index
            property int currentPageIndex: {
              var pages = pluginApi?.pluginSettings?.pages || [];
              var currentId = pluginApi?.pluginSettings?.current_page_id || 0;
              for (var i = 0; i < pages.length; i++) {
                if (pages[i].id === currentId) {
                  return i;
                }
              }
              return 0;
            }

            // Dynamically create tabs based on pages
            Repeater {
              model: pluginApi?.pluginSettings?.pages || []

              delegate: NTabButton {
                required property int index
                required property var modelData
                id: tabButton
                text: modelData.name
                tabIndex: index
                checked: index === tabBar.currentIndex

                Component.onCompleted: {
                  topLeftRadius = root.theme.iRadiusM;
                  bottomLeftRadius = root.theme.iRadiusM;
                  topRightRadius = root.theme.iRadiusM;
                  bottomRightRadius = root.theme.iRadiusM;
                }

                onClicked: {
                  pluginApi.pluginSettings.current_page_id = modelData.id;
                  pluginApi.saveSettings();
                }
              }
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true

            RowLayout {
              spacing: root.theme.marginS
              Layout.bottomMargin: root.theme.marginM

              NTextInput {
                id: newTodoInput
                tooltipApi: root.pluginApi
                placeholderText: pluginApi?.tr("panel.add_todo.placeholder")
                Layout.fillWidth: true
                Keys.onReturnPressed: addTodo()
              }

              // Priority selector using a simplified approach
              Item {
                Layout.preferredWidth: 120
                Layout.preferredHeight: root.theme.baseWidgetSize * 0.95

                Rectangle {
                  anchors.fill: parent
                  color: "transparent"
                  border.color: root.theme.mOutline
                  border.width: root.theme.borderS
                  radius: root.theme.iRadiusS

                  Row {
                    anchors.fill: parent
                    spacing: 1

                    Rectangle {
                      id: highPriorityBtn
                      width: (parent.width - 2) / 3
                      height: parent.height
                      color: priorityGroup.currentPriority === "high" ? getPriorityColor("high") : "transparent"
                      radius: root.theme.iRadiusS

                      NText {
                        anchors.centerIn: parent
                        text: "H"
                        color: priorityGroup.currentPriority === "high" ? root.theme.mOnPrimary : getPriorityColor("high")
                        font.pointSize: root.theme.fontSizeS
                      }

                      MouseArea {
                        anchors.fill: parent
                        onClicked: priorityGroup.currentPriority = "high"
                      }
                    }

                    Rectangle {
                      id: mediumPriorityBtn
                      width: (parent.width - 2) / 3
                      height: parent.height
                      color: priorityGroup.currentPriority === "medium" ? getPriorityColor("medium") : "transparent"
                      radius: root.theme.iRadiusS

                      NText {
                        anchors.centerIn: parent
                        text: "M"
                        color: priorityGroup.currentPriority === "medium" ? root.theme.mOnPrimary : getPriorityColor("medium")
                        font.pointSize: root.theme.fontSizeS
                      }

                      MouseArea {
                        anchors.fill: parent
                        onClicked: priorityGroup.currentPriority = "medium"
                      }
                    }

                    Rectangle {
                      id: lowPriorityBtn
                      width: parent.width - (highPriorityBtn.width + mediumPriorityBtn.width + 2)
                      height: parent.height
                      color: priorityGroup.currentPriority === "low" ? getPriorityColor("low") : "transparent"
                      radius: root.theme.iRadiusS

                      NText {
                        anchors.centerIn: parent
                        text: "L"
                        color: priorityGroup.currentPriority === "low" ? root.theme.mOnPrimary : getPriorityColor("low")
                        font.pointSize: root.theme.fontSizeS
                      }

                      MouseArea {
                        anchors.fill: parent
                        onClicked: priorityGroup.currentPriority = "low"
                      }
                    }
                  }
                }
              }

              // Define the priority group as a separate object
              QtObject {
                id: priorityGroup
                property string currentPriority: "medium"
              }

              AtmoIconButton {
                icon: "plus"
                baseSize: root.theme.baseWidgetSize * 1.2
                customRadius: root.theme.iRadiusS
                onClicked: {
                  addTodo();
                  priorityGroup.currentPriority = "medium"; // Reset to default after adding
                }
              }
            }

            ListView {
              id: todoListView
              Layout.fillWidth: true
              Layout.fillHeight: true
              clip: true
              model: root.filteredTodosModel
              spacing: root.theme.marginS
              boundsBehavior: Flickable.StopAtBounds
              flickableDirection: Flickable.VerticalFlick

              delegate: TodoDragItem {
                id: delegateItem
                width: ListView.view.width
                height: root.theme.baseWidgetSize + root.theme.marginS

                required property int index
                required property var modelData

                // Properties for drag functionality
                property int dragStartY: 0
                property int itemSpacing: root.theme.marginS

                // Properties for edit functionality
                property bool editing: false
                property string originalText: ""

                // Methods for edit functionality
                function startEdit() {
                  editing = true;
                  originalText = modelData.text;
                }

                function saveEdit() {
                  if (mainInstance && todoTextEdit.text.trim() !== "") {
                    updateTodo(modelData.id, {
                                 text: todoTextEdit.text.trim()
                               });
                  }
                  editing = false;
                }

                function cancelEdit() {
                  editing = false;
                  // Restore the original text when cancelling
                  if (todoTextEdit) {
                    todoTextEdit.text = originalText;
                  }
                }

                // Watch for editing property changes to handle focus
                onEditingChanged: {
                  if (editing) {
                    // Use a timer to delay the focus operation
                    var timer = Qt.createQmlObject("
                            import QtQuick 2.0;
                            Timer {
                                interval: 50;
                                running: true;
                                onTriggered: {
                                    if (todoTextEdit && todoTextEdit.input) {
                                        todoTextEdit.input.forceActiveFocus();
                                    }
                                }
                            }", delegateItem);
                  }
                }

                // Position binding for non-dragging state
                y: {
                  if (delegateItem.dragging) {
                    return delegateItem.y;
                  }

                  var draggedIndex = -1;
                  var targetIndex = -1;
                  for (var i = 0; i < todoListView.count; i++) {
                    const item = todoListView.itemAtIndex(i) as TodoDragItem;
                    if (item && item.dragging) {
                      draggedIndex = item.dragStartIndex;
                      targetIndex = item.dragTargetIndex;
                      break;
                    }
                  }

                  // If an item is being dragged, adjust positions
                  if (draggedIndex !== -1 && targetIndex !== -1 && draggedIndex !== targetIndex) {
                    var currentIndex = delegateItem.index;

                    if (draggedIndex < targetIndex) {
                      if (currentIndex > draggedIndex && currentIndex <= targetIndex) {
                        return (currentIndex - 1) * (delegateItem.height + delegateItem.itemSpacing);
                      }
                    } else {
                      if (currentIndex >= targetIndex && currentIndex < draggedIndex) {
                        return (currentIndex + 1) * (delegateItem.height + delegateItem.itemSpacing);
                      }
                    }
                  }

                  return delegateItem.index * (delegateItem.height + delegateItem.itemSpacing);
                }

                // Behavior for smooth animation when not dragging
                Behavior on y {
                  enabled: !delegateItem.dragging
                  NumberAnimation {
                    duration: root.theme.animationNormal
                    easing.type: Easing.OutQuad
                  }
                }

                // The actual todo item rectangle
                Rectangle {
                  anchors.fill: parent
                  color: root.theme.mSurface
                  radius: root.theme.radiusS

                  // Mouse area for clicking the entire item to view details
                  MouseArea {
                    anchors.fill: parent
                    onClicked: {
                      if (!delegateItem.editing) {
                        root.openTodoDetails(modelData);
                      }
                    }
                  }

                  RowLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: root.theme.marginM
                    anchors.rightMargin: root.theme.marginM
                    spacing: root.theme.marginS

                    // Drag handle
                    Item {
                      id: dragHandle

                      Layout.preferredWidth: root.theme.baseWidgetSize * 0.5
                      Layout.preferredHeight: root.theme.baseWidgetSize * 0.8

                      AtmoIcon {
                        id: dragHandleIcon
                        anchors.centerIn: parent
                        icon: "grip-vertical"
                        pointSize: root.theme.fontSizeM
                        color: root.theme.mOnSurfaceVariant
                        opacity: 0.5

                        states: [
                          State {
                            name: "hovered"
                            when: dragHandleMouseArea.containsMouse
                            PropertyChanges {
                              dragHandleIcon.opacity: 1.0
                              dragHandleIcon.color: root.theme.mOnSurface
                            }
                          }
                        ]

                        transitions: [
                          Transition {
                            from: "*"
                            to: "hovered"
                            NumberAnimation {
                              properties: "opacity"
                              duration: 150
                            }
                          },
                          Transition {
                            from: "hovered"
                            to: "*"
                            NumberAnimation {
                              properties: "opacity"
                              duration: 150
                            }
                          }
                        ]
                      }

                      MouseArea {
                        id: dragHandleMouseArea

                        anchors.fill: parent
                        cursorShape: Qt.SizeVerCursor
                        hoverEnabled: true
                        preventStealing: false
                        z: 1000

                        onPressed: mouse => {
                                     delegateItem.dragStartIndex = delegateItem.index;
                                     delegateItem.dragTargetIndex = delegateItem.index;
                                     delegateItem.dragStartY = delegateItem.y;
                                     delegateItem.dragging = true;
                                     delegateItem.z = 999;

                                     // Signal that interaction started (prevents panel close)
                                     preventStealing = true;
                                   }

                        onPositionChanged: mouse => {
                                             if (delegateItem.dragging) {
                                               var dy = mouse.y - dragHandle.height / 2;
                                               var newY = delegateItem.y + dy;

                                               // Constrain within bounds
                                               newY = Math.max(0, Math.min(newY, todoListView.contentHeight - delegateItem.height));
                                               delegateItem.y = newY;

                                               // Calculate target index (but don't apply yet)
                                               var targetIndex = Math.floor((newY + delegateItem.height / 2) / (delegateItem.height + delegateItem.itemSpacing));
                                               targetIndex = Math.max(0, Math.min(targetIndex, todoListView.count - 1));

                                               delegateItem.dragTargetIndex = targetIndex;
                                             }
                                           }

                        onReleased: {
                          // Apply the model change now that drag is complete
                          if (delegateItem.dragStartIndex !== -1 && delegateItem.dragTargetIndex !== -1 && delegateItem.dragStartIndex !== delegateItem.dragTargetIndex) {
                            moveTodoItem(delegateItem.dragStartIndex, delegateItem.dragTargetIndex);
                          }

                          delegateItem.dragging = false;
                          delegateItem.dragStartIndex = -1;
                          delegateItem.dragTargetIndex = -1;
                          delegateItem.z = 0;

                          // Reset interaction prevention
                          preventStealing = false;
                        }

                        onCanceled: {
                          // Handle cancel (e.g., ESC key pressed during drag)
                          delegateItem.dragging = false;
                          delegateItem.dragStartIndex = -1;
                          delegateItem.dragTargetIndex = -1;
                          delegateItem.z = 0;

                          // Reset interaction prevention
                          preventStealing = false;
                        }
                      }
                    }

                    // Priority indicator - a colored vertical line
                    Rectangle {
                      id: priorityIndicator
                      Layout.preferredWidth: 4  // Width of the priority line
                      Layout.preferredHeight: parent.height - root.theme.marginS
                      Layout.alignment: Qt.AlignVCenter  // Align vertically centered
                      radius: root.theme.iRadiusXXXS

                      // Determine color based on priority using helper function
                      color: {
                        if (pluginApi) {
                          return getPriorityColor(modelData.priority || "medium");
                        } else {
                          // Fallback to default colors if pluginApi is not ready
                          var priority = modelData.priority || "medium";
                          if (priority === "high") {
                            return root.theme.mError;
                          } else if (priority === "low") {
                            return root.theme.mOnSurfaceVariant;
                          } else {
                            return root.theme.mPrimary;
                          }
                        }
                      }
                    }

                    // Checkbox
                    Item {
                      Layout.preferredWidth: root.theme.baseWidgetSize * 0.7
                      Layout.preferredHeight: root.theme.baseWidgetSize * 0.7

                      Rectangle {
                        id: box

                        anchors.fill: parent
                        radius: root.theme.iRadiusXS
                        color: modelData.completed ? root.theme.mPrimary : root.theme.mSurface
                        border.color: root.theme.mOutline
                        border.width: root.theme.borderS

                        Behavior on color {
                          ColorAnimation {
                            duration: root.theme.animationFast
                          }
                        }

                        AtmoIcon {
                          visible: modelData.completed
                          anchors.centerIn: parent
                          anchors.horizontalCenterOffset: -1
                          icon: "check"
                          color: root.theme.mOnPrimary
                          pointSize: Math.max(root.theme.fontSizeXS, root.theme.baseWidgetSize * 0.7 * 0.5)
                        }

                        MouseArea {
                          anchors.fill: parent
                          cursorShape: Qt.PointingHandCursor
                          onClicked: {
                            toggleTodo(modelData.id, modelData.completed);
                          }
                        }
                      }
                    }

                    // Text container (using Layout to fit in the RowLayout)
                    Item {
                      Layout.fillWidth: true
                      Layout.preferredHeight: parent.height

                      // Normal text display
                      NText {
                        id: todoTextDisplay
                        visible: !delegateItem.editing
                        text: modelData.text
                        color: modelData.completed ? root.theme.mOnSurfaceVariant : root.theme.mOnSurface
                        font.strikeout: modelData.completed
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        anchors.fill: parent
                        anchors.leftMargin: root.theme.marginS
                        anchors.rightMargin: root.theme.marginS
                      }

                      // Edit text field - Using TextField directly to have more control
                      Item {
                        id: todoTextEditContainer
                        visible: delegateItem.editing
                        anchors.fill: parent
                        anchors.leftMargin: root.theme.marginS
                        anchors.rightMargin: root.theme.baseWidgetSize * 0.4
                        height: parent.height * 0.8
                        anchors.verticalCenter: parent.verticalCenter

                        TextField {
                          id: todoTextEdit
                          anchors.fill: parent
                          anchors.rightMargin: root.theme.baseWidgetSize * 0.8
                          text: modelData.text

                          verticalAlignment: TextInput.AlignVCenter

                          echoMode: TextInput.Normal
                          color: root.theme.mOnSurface
                          placeholderTextColor: Qt.alpha(root.theme.mOnSurfaceVariant, 0.6)

                          selectByMouse: true

                          topPadding: 0
                          bottomPadding: 0
                          leftPadding: root.theme.marginS
                          rightPadding: root.theme.baseWidgetSize * 0.6

                          font.family: Settings.data.ui.fontDefault
                          font.pointSize: root.theme.fontSizeS * root.theme.uiScaleRatio
                          font.weight: root.theme.fontWeightRegular

                          // Remove the frame/background to eliminate border
                          background: null

                          Keys.onReturnPressed: {
                            delegateItem.saveEdit();
                          }

                          Keys.onEscapePressed: {
                            delegateItem.cancelEdit();
                          }

                          // Set focus when visible
                          onVisibleChanged: {
                            if (visible) {
                              Qt.callLater(function () {
                                todoTextEdit.forceActiveFocus();
                              });
                            }
                          }
                        }

                        // Clear button
                        Item {
                          implicitWidth: root.theme.baseWidgetSize * 1.1
                          implicitHeight: root.theme.baseWidgetSize * 1.1

                          anchors.right: parent.right
                          anchors.verticalCenter: parent.verticalCenter
                          anchors.rightMargin: root.theme.marginM

                          visible: todoTextEdit.text.length > 0

                          AtmoIcon {
                            id: clearButtonIcon
                            anchors.centerIn: parent
                            icon: "backspace"
                            pointSize: root.theme.fontSizeL
                            color: root.theme.mOnSurfaceVariant
                            opacity: 0.5

                            MouseArea {
                              id: clearMouseArea
                              anchors.fill: parent
                              hoverEnabled: true
                              cursorShape: Qt.PointingHandCursor
                              onClicked: {
                                todoTextEdit.clear();
                                todoTextEdit.forceActiveFocus();
                              }

                              states: [
                                State {
                                  name: "hovered"
                                  when: clearMouseArea.containsMouse
                                  PropertyChanges {
                                    clearButtonIcon.opacity: 1.0
                                    clearButtonIcon.color: root.theme.mError
                                  }
                                }
                              ]

                              transitions: [
                                Transition {
                                  from: "*"
                                  to: "hovered"
                                  NumberAnimation {
                                    properties: "opacity"
                                    duration: 150
                                  }
                                },
                                Transition {
                                  from: "hovered"
                                  to: "*"
                                  NumberAnimation {
                                    properties: "opacity"
                                    duration: 150
                                  }
                                }
                              ]
                            }
                          }
                        }
                      }
                    }

                    // Edit button (only show when not editing)
                    Item {
                      Layout.preferredWidth: root.theme.baseWidgetSize * 0.8
                      Layout.preferredHeight: parent.height
                      visible: !delegateItem.editing

                      Item {
                        id: editButtonContainer
                        anchors.centerIn: parent

                        implicitWidth: root.theme.baseWidgetSize * 0.8
                        implicitHeight: root.theme.baseWidgetSize * 0.8

                        AtmoIcon {
                          id: editButtonIcon
                          anchors.centerIn: parent
                          icon: "pencil"
                          pointSize: root.theme.fontSizeM
                          color: root.theme.mOnSurfaceVariant
                          opacity: 0.5

                          MouseArea {
                            id: editMouseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                              delegateItem.startEdit();
                            }
                          }

                          ToolTip {
                            id: editToolTip
                            text: pluginApi?.tr("panel.todo_item.edit_button_tooltip")
                            delay: 1000
                            parent: editButtonIcon
                            visible: editMouseArea.containsMouse

                            contentItem: NText {
                              text: editToolTip.text
                              color: root.theme.mOnPrimary
                              font.pointSize: root.theme.fontSizeXS
                            }

                            background: Rectangle {
                              color: root.theme.mPrimary
                              radius: root.theme.iRadiusS
                              border.color: Qt.rgba(0, 0, 0, 0.2)
                              border.width: root.theme.borderS
                            }
                          }

                          states: [
                            State {
                              name: "hovered"
                              when: editMouseArea.containsMouse
                              PropertyChanges {
                                editButtonIcon.opacity: 1.0
                                editButtonIcon.color: root.theme.mPrimary
                              }
                            }
                          ]

                          transitions: [
                            Transition {
                              from: "*"
                              to: "hovered"
                              NumberAnimation {
                                properties: "opacity"
                                duration: 150
                              }
                            },
                            Transition {
                              from: "hovered"
                              to: "*"
                              NumberAnimation {
                                properties: "opacity"
                                duration: 150
                              }
                            }
                          ]
                        }
                      }
                    }

                    // Copy button (only show when not editing)
                    Item {
                      Layout.preferredWidth: root.theme.baseWidgetSize * 0.8
                      Layout.preferredHeight: parent.height
                      visible: !delegateItem.editing

                      Item {
                        id: copyButtonContainer
                        anchors.centerIn: parent

                        implicitWidth: root.theme.baseWidgetSize * 0.8
                        implicitHeight: root.theme.baseWidgetSize * 0.8

                        AtmoIcon {
                          id: copyButtonIcon
                          anchors.centerIn: parent
                          icon: "copy"
                          pointSize: root.theme.fontSizeM
                          color: root.theme.mOnSurfaceVariant
                          opacity: 0.5

                          MouseArea {
                            id: copyMouseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                              Quickshell.clipboardText = modelData.text;
                              root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("panel.todo_item.copied") });
                            }
                          }

                          ToolTip {
                            id: copyToolTip
                            text: pluginApi?.tr("panel.todo_item.copy_button_tooltip")
                            delay: 1000
                            parent: copyButtonIcon
                            visible: copyMouseArea.containsMouse

                            contentItem: NText {
                              text: copyToolTip.text
                              color: root.theme.mOnPrimary
                              font.pointSize: root.theme.fontSizeXS
                            }

                            background: Rectangle {
                              color: root.theme.mPrimary
                              radius: root.theme.iRadiusS
                              border.color: Qt.rgba(0, 0, 0, 0.2)
                              border.width: root.theme.borderS
                            }
                          }

                          states: [
                            State {
                              name: "hovered"
                              when: copyMouseArea.containsMouse
                              PropertyChanges {
                                copyButtonIcon.opacity: 1.0
                                copyButtonIcon.color: root.theme.mPrimary
                              }
                            }
                          ]

                          transitions: [
                            Transition {
                              from: "*"
                              to: "hovered"
                              NumberAnimation {
                                properties: "opacity"
                                duration: 150
                              }
                            },
                            Transition {
                              from: "hovered"
                              to: "*"
                              NumberAnimation {
                                properties: "opacity"
                                duration: 150
                              }
                            }
                          ]
                        }
                      }
                    }

                    // Save/Cancel buttons (only show when editing)
                    Item {
                      implicitWidth: root.theme.baseWidgetSize * 0.8
                      implicitHeight: root.theme.baseWidgetSize * 0.8
                      visible: delegateItem.editing

                      RowLayout {
                        id: editButtonsRow
                        anchors.centerIn: parent
                        spacing: root.theme.baseWidgetSize * 0.1

                        // Save button
                        Item {
                          implicitWidth: root.theme.baseWidgetSize * 1.0
                          implicitHeight: root.theme.baseWidgetSize * 1.0

                          AtmoIcon {
                            id: saveButtonIcon
                            anchors.centerIn: parent
                            icon: "check"
                            pointSize: root.theme.fontSizeM
                            color: root.theme.mOnSurfaceVariant
                            opacity: 0.5

                            MouseArea {
                              id: saveMouseArea
                              anchors.fill: parent
                              hoverEnabled: true
                              cursorShape: Qt.PointingHandCursor
                              onClicked: {
                                delegateItem.saveEdit();
                              }

                              states: [
                                State {
                                  name: "hovered"
                                  when: saveMouseArea.containsMouse
                                  PropertyChanges {
                                    saveButtonIcon.opacity: 1.0
                                    saveButtonIcon.color: root.theme.mPrimary
                                  }
                                }
                              ]

                              transitions: [
                                Transition {
                                  from: "*"
                                  to: "hovered"
                                  NumberAnimation {
                                    properties: "opacity"
                                    duration: 150
                                  }
                                },
                                Transition {
                                  from: "hovered"
                                  to: "*"
                                  NumberAnimation {
                                    properties: "opacity"
                                    duration: 150
                                  }
                                }
                              ]
                            }
                          }
                        }

                        // Cancel button
                        Item {
                          implicitWidth: root.theme.baseWidgetSize * 1.0
                          implicitHeight: root.theme.baseWidgetSize * 1.0

                          AtmoIcon {
                            id: cancelButtonIcon
                            anchors.centerIn: parent
                            icon: "x"
                            pointSize: root.theme.fontSizeM
                            color: root.theme.mOnSurfaceVariant
                            opacity: 0.5

                            MouseArea {
                              id: cancelMouseArea
                              anchors.fill: parent
                              hoverEnabled: true
                              cursorShape: Qt.PointingHandCursor
                              onClicked: {
                                delegateItem.cancelEdit();
                              }

                              states: [
                                State {
                                  name: "hovered"
                                  when: cancelMouseArea.containsMouse
                                  PropertyChanges {
                                    cancelButtonIcon.opacity: 1.0
                                    cancelButtonIcon.color: root.theme.mOnSurface
                                  }
                                }
                              ]

                              transitions: [
                                Transition {
                                  from: "*"
                                  to: "hovered"
                                  NumberAnimation {
                                    properties: "opacity"
                                    duration: 150
                                  }
                                },
                                Transition {
                                  from: "hovered"
                                  to: "*"
                                  NumberAnimation {
                                    properties: "opacity"
                                    duration: 150
                                  }
                                }
                              ]
                            }
                          }
                        }
                      }
                    }

                    // Delete button
                    Item {
                      id: deleteButtonContainer
                      implicitWidth: root.theme.baseWidgetSize * 0.8
                      implicitHeight: root.theme.baseWidgetSize * 0.8

                      AtmoIcon {
                        id: deleteButtonIcon
                        anchors.centerIn: parent
                        icon: "x"
                        pointSize: root.theme.fontSizeM
                        color: root.theme.mOnSurfaceVariant
                        opacity: 0.5
                        visible: !delegateItem.editing

                        MouseArea {
                          id: mouseArea
                          anchors.fill: parent
                          hoverEnabled: true
                          cursorShape: Qt.PointingHandCursor
                          onClicked: {
                            removeTodo(modelData.id);
                          }
                        }

                        ToolTip {
                          id: deleteToolTip
                          text: pluginApi?.tr("panel.todo_item.delete_button_tooltip")
                          delay: 1000
                          parent: deleteButtonIcon
                          visible: mouseArea.containsMouse

                          contentItem: NText {
                            text: deleteToolTip.text
                            color: root.theme.mOnError
                            font.pointSize: root.theme.fontSizeXS
                          }

                          background: Rectangle {
                            color: root.theme.mError
                            radius: root.theme.iRadiusS
                            border.color: Qt.rgba(0, 0, 0, 0.2)
                            border.width: root.theme.borderS
                          }
                        }

                        states: [
                          State {
                            name: "hovered"
                            when: mouseArea.containsMouse
                            PropertyChanges {
                              deleteButtonIcon.opacity: 1.0
                              deleteButtonIcon.color: root.theme.mError
                            }
                          }
                        ]

                        transitions: [
                          Transition {
                            from: "*"
                            to: "hovered"
                            NumberAnimation {
                              properties: "opacity"
                              duration: 150
                            }
                          },
                          Transition {
                            from: "hovered"
                            to: "*"
                            NumberAnimation {
                              properties: "opacity"
                              duration: 150
                            }
                          }
                        ]
                      }
                    }
                  }
                }
              }

              highlightRangeMode: ListView.NoHighlightRange
              preferredHighlightBegin: 0
              preferredHighlightEnd: 0

              header: null
            }

            // Empty state overlay - using a separate container that doesn't interfere with layout
            Item {
              Layout.fillWidth: true
              Layout.fillHeight: true
              Layout.alignment: Qt.AlignCenter
              visible: root.filteredTodosModel.count === 0 && root.showEmptyState

              NText {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -100
                text: pluginApi?.tr("panel.empty_state.message")
                color: root.theme.mOnSurfaceVariant
                font.pointSize: root.theme.fontSizeM
                font.weight: Font.Normal
              }
            }
          }
        }
      }
    }
  }

  // Dialog for displaying todo details
  Popup {
    id: detailDialog

    property var todoId: 0
    property string todoText: ""
    property bool todoCompleted: false
    property string todoCreatedAt: ""
    property int todoPageId: 0
    property string todoPriority: "medium"
    property string todoDetails: ""

    x: (parent.width - width) / 2
    y: (parent.height - height) / 2
    width: 680 * root.theme.uiScaleRatio
    height: 480 * root.theme.uiScaleRatio
    modal: true
    focus: true
    padding: 0

    // Background
    background: Rectangle {
      color: root.theme.mSurface
      radius: root.theme.radiusL
      border.color: root.theme.mOutline
      border.width: root.theme.borderS
    }

    // Content
    contentItem: Item {
      anchors.fill: parent

      // Header bar
      Rectangle {
        id: headerBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 48 * root.theme.uiScaleRatio
        color: root.theme.mPrimary
        radius: root.theme.radiusL
        topLeftRadius: root.theme.radiusL
        topRightRadius: root.theme.radiusL
        bottomLeftRadius: 0
        bottomRightRadius: 0

        RowLayout {
          anchors.fill: parent
          anchors.leftMargin: root.theme.marginL
          anchors.rightMargin: root.theme.marginM

          AtmoIcon {
            icon: "clipboard-check"
            pointSize: root.theme.fontSizeL
            color: root.theme.mOnPrimary
          }

          NText {
            text: pluginApi?.tr("panel.todo_details.title")
            font.pointSize: root.theme.fontSizeL
            font.weight: Font.Bold
            color: root.theme.mOnPrimary
            Layout.fillWidth: true
          }

          AtmoIconButton {
            icon: "x"
            colorBg: Qt.rgba(1, 1, 1, 0.15)
            colorBgHover: Qt.rgba(1, 1, 1, 0.3)
            colorFg: root.theme.mOnPrimary
            baseSize: root.theme.baseWidgetSize
            onClicked: detailDialog.close()
          }
        }
      }

      // Scrollable content (below header)
      Flickable {
        id: detailFlick
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: headerBar.bottom
        anchors.bottom: parent.bottom
        contentWidth: width
        contentHeight: contentColumn.implicitHeight + root.theme.marginL
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
          id: contentColumn
          anchors.fill: parent
          anchors.leftMargin: root.theme.marginL * 1.2
          anchors.rightMargin: root.theme.marginL * 1.2
          anchors.topMargin: root.theme.marginL
          anchors.bottomMargin: root.theme.marginL * 2
          spacing: root.theme.marginL

          // Todo text with priority indicator
          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginM

            // Priority color bar
            Rectangle {
              Layout.preferredWidth: 4
              Layout.preferredHeight: todoTextItem.implicitHeight
              radius: root.theme.iRadiusXXXS
              color: getPriorityColor(detailDialog.todoPriority)
            }

            NText {
              id: todoTextItem
              text: detailDialog.todoText
              font.pointSize: root.theme.fontSizeL
              font.weight: Font.Bold
              color: root.theme.mOnSurface
              wrapMode: Text.Wrap
              Layout.fillWidth: true
            }
          }

          // Details section with add/edit button
          ColumnLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginM

            // Divider before details
            Rectangle {
              height: 1
              color: root.theme.mOutline
              opacity: 0.3
              Layout.fillWidth: true
            }

            // Label + Add/Edit button row
            RowLayout {
              Layout.fillWidth: true
              spacing: root.theme.marginS

              NText {
                text: pluginApi?.tr("panel.todo_details.label_details")
                font.pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurfaceVariant
                Layout.preferredWidth: 78 * root.theme.uiScaleRatio
                Layout.alignment: Qt.AlignVCenter
              }

              // Spacer to push buttons to the right
              Item {
                Layout.fillWidth: true
              }

              // Copy button for details
              NButton {
                visible: !detailsEditMode && detailDialog.todoDetails.length > 0
                icon: "copy"
                text: pluginApi?.tr("panel.todo_details.copy_details_button_tooltip")
                backgroundColor: root.theme.mPrimary
                textColor: root.theme.mOnPrimary
                fontSize: root.theme.fontSizeS
                onClicked: {
                  Quickshell.clipboardText = detailDialog.todoDetails;
                  root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("panel.todo_details.copied_details") });
                }
                ToolTip {
                  id: copyDetailsToolTip
                  text: pluginApi?.tr("panel.todo_details.copy_details_button_tooltip")
                  delay: 1000
                  parent: parent
                  visible: parent.hovered
                  contentItem: NText {
                    text: copyDetailsToolTip.text
                    color: root.theme.mOnPrimary
                    font.pointSize: root.theme.fontSizeXS
                  }
                  background: Rectangle {
                    color: root.theme.mPrimary
                    radius: root.theme.iRadiusS
                    border.color: Qt.rgba(0, 0, 0, 0.2)
                    border.width: root.theme.borderS
                  }
                }
              }

              NButton {
                text: detailDialog.todoDetails.length > 0 ? pluginApi?.tr("panel.todo_details.button_edit_details") : pluginApi?.tr("panel.todo_details.button_add_details")
                icon: "pencil"
                backgroundColor: root.theme.mPrimary
                textColor: root.theme.mOnPrimary
                fontSize: root.theme.fontSizeS
                visible: !detailsEditMode
                onClicked: {
                  detailsEditMode = true;
                  Qt.callLater(function () {
                    detailsTextArea.text = detailDialog.todoDetails;
                    detailsTextArea.forceActiveFocus();
                  });
                }
              }
            }

            // View mode
            Rectangle {
              Layout.fillWidth: true
              Layout.preferredHeight: detailText.implicitHeight + root.theme.marginM * 2
              visible: detailDialog.todoDetails.length > 0 && !detailsEditMode

              color: root.theme.mSurfaceVariant
              radius: root.theme.iRadiusM
              opacity: 0.8

              NText {
                id: detailText
                text: detailDialog.todoDetails
                anchors.fill: parent
                anchors.margins: root.theme.marginM

                font.pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurface
                wrapMode: Text.Wrap
                verticalAlignment: Text.AlignVCenter
              }
            }

            // Edit mode (TextArea)
            ScrollView {
              id: detailsScroll
              visible: detailsEditMode
              Layout.fillWidth: true
              Layout.preferredHeight: 200 * root.theme.uiScaleRatio
              clip: true

              TextArea {
                id: detailsTextArea
                text: detailDialog.todoDetails
                width: parent.width
                wrapMode: TextArea.Wrap
                color: root.theme.mOnSurface
                background: Rectangle {
                  color: root.theme.mSurfaceVariant
                  radius: root.theme.iRadiusS
                }
                Keys.onEscapePressed: {
                  detailsEditMode = false;
                }
              }
            }

            // Save/Cancel buttons for details edit
            RowLayout {
              Layout.fillWidth: true
              spacing: root.theme.marginS
              visible: detailsEditMode

              NButton {
                text: pluginApi?.tr("panel.todo_details.button_save")
                backgroundColor: root.theme.mPrimary
                textColor: root.theme.mOnPrimary
                onClicked: {
                  updateTodo(detailDialog.todoId, {
                               details: detailsTextArea.text
                             });
                  detailDialog.todoDetails = detailsTextArea.text;
                  detailsEditMode = false;
                }
              }

              NButton {
                text: pluginApi?.tr("panel.todo_details.button_cancel")
                backgroundColor: root.theme.mPrimary
                textColor: root.theme.mOnPrimary
                onClicked: {
                  detailsEditMode = false;
                }
              }
            }
          }

          // Divider
          Rectangle {
            height: 1
            color: root.theme.mOutline
            opacity: 0.3
            Layout.fillWidth: true
          }

          // Details
          ColumnLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginS

            // Page
            RowLayout {
              spacing: root.theme.marginM
              Layout.fillWidth: true

              AtmoIcon {
                icon: "folder"
                pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurfaceVariant
              }

              NText {
                text: pluginApi?.tr("panel.todo_details.label_page")
                font.pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurfaceVariant
                Layout.preferredWidth: 78 * root.theme.uiScaleRatio
                Layout.alignment: Qt.AlignVCenter
              }

              NText {
                text: getPageName(detailDialog.todoPageId)
                font.pointSize: root.theme.fontSizeS
                font.weight: Font.Medium
                color: root.theme.mOnSurface
                Layout.alignment: Qt.AlignVCenter
              }
            }

            // Status
            RowLayout {
              spacing: root.theme.marginM
              Layout.fillWidth: true

              AtmoIcon {
                icon: detailDialog.todoCompleted ? "circle-check" : "clock"
                pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurfaceVariant
              }

              NText {
                text: pluginApi?.tr("panel.todo_details.label_status")
                font.pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurfaceVariant
                Layout.preferredWidth: 78 * root.theme.uiScaleRatio
                Layout.alignment: Qt.AlignVCenter
              }

              NText {
                text: detailDialog.todoCompleted ? pluginApi?.tr("panel.todo_details.status_completed") : pluginApi?.tr("panel.todo_details.status_pending")
                font.pointSize: root.theme.fontSizeS
                font.weight: Font.Medium
                color: detailDialog.todoCompleted ? root.theme.mPrimary : root.theme.mError
                Layout.alignment: Qt.AlignVCenter
              }
            }

            // Priority
            RowLayout {
              spacing: root.theme.marginM
              Layout.fillWidth: true

              AtmoIcon {
                icon: "flag"
                pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurfaceVariant
              }

              NText {
                text: pluginApi?.tr("panel.todo_details.label_priority")
                font.pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurfaceVariant
                Layout.preferredWidth: 78 * root.theme.uiScaleRatio
                Layout.alignment: Qt.AlignVCenter
              }

              // Priority selector with H/M/L buttons
              RowLayout {
                spacing: root.theme.marginXS

                // High priority button
                Rectangle {
                  width: 28
                  height: 28
                  radius: root.theme.iRadiusXXS
                  color: detailDialog.todoPriority === "high" ? getPriorityColor("high") : Qt.rgba(getPriorityColor("high").r, getPriorityColor("high").g, getPriorityColor("high").b, 0.2)
                  border.color: detailDialog.todoPriority === "high" ? getPriorityColor("high") : "transparent"
                  border.width: root.theme.borderM

                  NText {
                    anchors.centerIn: parent
                    text: "H"
                    color: detailDialog.todoPriority === "high" ? root.theme.mOnPrimary : getPriorityColor("high")
                    font.pointSize: root.theme.fontSizeS
                    font.weight: Font.Bold
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      updateTodo(detailDialog.todoId, {
                                   priority: "high"
                                 });
                      detailDialog.todoPriority = "high";
                    }
                  }
                }

                // Medium priority button
                Rectangle {
                  width: 28
                  height: 28
                  radius: root.theme.iRadiusXXS
                  color: detailDialog.todoPriority === "medium" ? getPriorityColor("medium") : Qt.rgba(getPriorityColor("medium").r, getPriorityColor("medium").g, getPriorityColor("medium").b, 0.2)
                  border.color: detailDialog.todoPriority === "medium" ? getPriorityColor("medium") : "transparent"
                  border.width: root.theme.borderM

                  NText {
                    anchors.centerIn: parent
                    text: "M"
                    color: detailDialog.todoPriority === "medium" ? root.theme.mOnPrimary : getPriorityColor("medium")
                    font.pointSize: root.theme.fontSizeS
                    font.weight: Font.Bold
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      updateTodo(detailDialog.todoId, {
                                   priority: "medium"
                                 });
                      detailDialog.todoPriority = "medium";
                    }
                  }
                }

                // Low priority button
                Rectangle {
                  width: 28
                  height: 28
                  radius: root.theme.iRadiusXXS
                  color: detailDialog.todoPriority === "low" ? getPriorityColor("low") : Qt.rgba(getPriorityColor("low").r, getPriorityColor("low").g, getPriorityColor("low").b, 0.2)
                  border.color: detailDialog.todoPriority === "low" ? getPriorityColor("low") : "transparent"
                  border.width: root.theme.borderM

                  NText {
                    anchors.centerIn: parent
                    text: "L"
                    color: detailDialog.todoPriority === "low" ? root.theme.mOnPrimary : getPriorityColor("low")
                    font.pointSize: root.theme.fontSizeS
                    font.weight: Font.Bold
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      updateTodo(detailDialog.todoId, {
                                   priority: "low"
                                 });
                      detailDialog.todoPriority = "low";
                    }
                  }
                }
              }
            }

            // Created date
            RowLayout {
              spacing: root.theme.marginM
              Layout.fillWidth: true

              AtmoIcon {
                icon: "calendar"
                pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurfaceVariant
              }

              NText {
                text: pluginApi?.tr("panel.todo_details.label_created")
                font.pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurfaceVariant
                Layout.preferredWidth: 78 * root.theme.uiScaleRatio
                Layout.alignment: Qt.AlignVCenter
              }

              NText {
                text: new Date(detailDialog.todoCreatedAt).toLocaleString()
                font.pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurface
                wrapMode: Text.Wrap
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
              }
            }
          }

          // Spacer to provide bottom padding
          Item {
            Layout.preferredHeight: root.theme.marginL * 2
            Layout.fillWidth: true
          }
        }
      }
    }
  }

  function addTodo() {
    var text = newTodoInput.text.trim();
    if (!text || !mainInstance)
      return;

    var currentPageId = pluginApi?.pluginSettings?.current_page_id || 0;
    mainInstance.createTodo(text, priorityGroup.currentPriority, currentPageId);
    newTodoInput.text = "";
  }

  // Internal utility functions
  function updateTodo(todoId, updates) {
    if (!mainInstance)
      return false;
    return mainInstance.updateTodo(todoId, updates);
  }

  // Helper function to remove a todo by ID
  function removeTodo(todoId) {
    if (!mainInstance) {
      Logger.e("Todo", "mainInstance is null, cannot delete todo");
      return false;
    }
    return mainInstance.deleteTodo(todoId);
  }

  // Helper function to toggle todo completion status
  function toggleTodo(todoId, currentCompletedStatus) {
    if (!mainInstance) {
      Logger.e("Todo", "mainInstance is null, cannot toggle todo");
      return false;
    }

    // Use the existing updateTodo function to update only the completion status
    return updateTodo(todoId, {
                        completed: !currentCompletedStatus
                      });
  }

  // Helper function to clear completed todos for the current page
  function clearCompletedTodos() {
    var currentPageId = pluginApi?.pluginSettings?.current_page_id || 0;

    // Get all todos (rawTodos is synced via Binding from pluginSettings)
    var todos = root.rawTodos || [];
    var removedCount = 0;

    // Remove completed todos from current page
    for (var i = todos.length - 1; i >= 0; i--) {
      if (todos[i].completed && todos[i].pageId === currentPageId) {
        mainInstance.deleteTodo(todos[i].id);
        removedCount++;
      }
    }

    return removedCount;
  }

  // Helper function to move todo by index (for drag reorder)
  function moveTodoItem(fromIndex: int, toIndex: int) {
    if (!mainInstance) {
      Logger.e("Todo", "mainInstance is null, cannot move todo");
      return;
    }
    mainInstance.moveTodoItem(fromIndex, toIndex);
  }

  // Helper function to get priority color
  function getPriorityColor(priority) {
    // Validate priority
    var validPriorities = ["high", "medium", "low"];
    if (!priority || validPriorities.indexOf(priority) === -1) {
      priority = "medium";
    }

    if (!pluginApi) {
      return getThemeColor(priority);
    }

    var useCustomColors = pluginApi?.pluginSettings?.useCustomColors;
    if (useCustomColors) {
      var customColors = pluginApi?.pluginSettings?.priorityColors;
      if (customColors && customColors[priority]) {
        return customColors[priority];
      }
    }

    return getThemeColor(priority);
  }

  // Helper function to get theme color
  function getThemeColor(priority) {
    if (priority === "high")
      return root.theme.mError;
    if (priority === "low")
      return root.theme.mOnSurfaceVariant;
    return root.theme.mPrimary;
  }

  // Helper function to get page name by ID
  function getPageName(pageId) {
    var pages = pluginApi?.pluginSettings?.pages || [];
    for (var i = 0; i < pages.length; i++) {
      if (pages[i].id === pageId) {
        return pages[i].name;
      }
    }
    return "Unknown";
  }

  // Function to open the detailed view for a todo item
  function openTodoDetails(todo) {
    detailsEditMode = false;

    // Fill the detail dialog with the todo's information
    detailDialog.todoId = todo.id;
    detailDialog.todoText = todo.text;
    detailDialog.todoCompleted = todo.completed;
    detailDialog.todoCreatedAt = todo.createdAt;
    detailDialog.todoPageId = todo.pageId;
    detailDialog.todoPriority = todo.priority;
    detailDialog.todoDetails = todo.details || "";

    detailDialog.open();
  }

  function loadTodos() {
    // Store the current scroll position and visible item
    var currentScrollPos = todoListView ? todoListView.contentY : 0;
    var currentVisibleIndex = todoListView ? todoListView.currentIndex : -1;

    // Clear model
    filteredTodosModel.clear();

    var pluginTodos = root.rawTodos;
    var currentPageId = root.currentPageId;

    // Process todos in a single pass and populate models directly
    for (var i = 0; i < pluginTodos.length; i++) {
      var todo = pluginTodos[i];
      if (todo.pageId === currentPageId) {
        var todoItem = {
          id: todo.id,
          text: todo.text,
          completed: todo.completed === true,
          createdAt: todo.createdAt,
          pageId: todo.pageId,
          priority: todo.priority,
          details: todo.details
        };

        // Add to filtered model if applicable
        if (root.showCompleted || !todo.completed) {
          filteredTodosModel.append(todoItem);
        }
      }
    }

    // Restore the scroll position and visible item
    if (todoListView) {
      Qt.callLater(function () {
        if (currentVisibleIndex >= 0 && currentVisibleIndex < filteredTodosModel.count) {
          todoListView.positionViewAtIndex(currentVisibleIndex, ListView.Beginning);
        } else if (currentScrollPos > 0) {
          todoListView.contentY = currentScrollPos;
        }
      });
    }

    // Check if the model is empty
    root.showEmptyState = (filteredTodosModel.count === 0);

    // Restore the scroll position
    if (todoListView) {
      Qt.callLater(function () {
        todoListView.contentY = currentScrollPos;
      });
    }

    // Check if the model is empty
    root.showEmptyState = (filteredTodosModel.count === 0);
  }
}
