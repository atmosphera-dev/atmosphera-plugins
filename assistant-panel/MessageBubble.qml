import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  property var message
  property var pluginApi

  readonly property int bubblePadding: root.theme.marginM

  signal regenerateRequested
  signal copyRequested(string text)
  signal editRequested(string id, string newText)

  property bool isEditing: false
  property string editBuffer: ""

  height: mainLayout.implicitHeight
  width: parent ? parent.width : 400

  // ---------------------------------------------------------
  // User Row Hover Logic
  // ---------------------------------------------------------
  // This MouseArea covers the entire row (full width) for User messages.
  // It sits in the background (z: 0) to allow buttons/text selection on top to work.
  MouseArea {
    id: userHoverArea
    visible: message.role === "user"
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.NoButton // Pass clicks through
    z: 0
  }

  RowLayout {
    id: mainLayout
    // Ensure layout sits above the background hover detection
    z: 1

    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    spacing: root.theme.marginS

    // ---------------------------------------------------------
    // Left Side Items (Assistant Avatar & Spacer for User)
    // ---------------------------------------------------------

    AtmoIcon {
      Layout.alignment: Qt.AlignTop
      visible: message.role === "assistant"
      icon: "sparkles"
      color: root.theme.mPrimary
      pointSize: root.theme.fontSizeL
      applyUiScale: false
    }

    Item {
      visible: message.role === "user"
      Layout.fillWidth: true
    }

    // ---------------------------------------------------------
    // Message Bubble
    // ---------------------------------------------------------
    Rectangle {
      id: bubbleRect

      Layout.maximumWidth: parent.width * 0.8
      Layout.preferredWidth: root.isEditing ? (parent.width * 0.8) : (contentCol.implicitWidth + (root.bubblePadding * 2))
      Layout.preferredHeight: contentCol.implicitHeight + (root.bubblePadding * 2)

      color: message.role === "user" ? root.theme.mSurfaceVariant : root.theme.mSurface
      radius: root.theme.radiusM

      // Sharp Corner Hack for User (Top Right)
      Rectangle {
        visible: message.role === "user"
        anchors.top: parent.top
        anchors.right: parent.right
        width: parent.radius
        height: parent.radius
        color: parent.color
      }

      // ---------------------------------------------------------
      // User Action Buttons (Floating Outside Left)
      // ---------------------------------------------------------
      Row {
        id: userActionButtons
        visible: message.role === "user" && !root.isEditing && (userHoverArea.containsMouse || copyBtnMouse.containsMouse || editBtnMouse.containsMouse)
        z: 2
        spacing: root.theme.marginXS

        anchors.right: parent.left
        anchors.top: parent.top
        anchors.rightMargin: root.theme.marginXS

        // Copy Button
        Rectangle {
          width: 28
          height: 28
          radius: 4
          color: copyBtnMouse.containsMouse ? root.theme.mSurfaceVariant : "transparent"

          AtmoIcon {
            anchors.centerIn: parent
            icon: "copy"
            pointSize: root.theme.fontSizeS
            applyUiScale: false
            color: copyBtnMouse.containsMouse ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
          }

          MouseArea {
            id: copyBtnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.copyRequested(message.content)

            ToolTip.visible: containsMouse
            ToolTip.text: pluginApi?.tr("chat.copy") ?? "Copy"
          }
        }

        // Edit Button
        Rectangle {
          width: 28
          height: 28
          radius: 4
          color: editBtnMouse.containsMouse ? root.theme.mSurfaceVariant : "transparent"

          AtmoIcon {
            anchors.centerIn: parent
            icon: "pencil"
            pointSize: root.theme.fontSizeS
            applyUiScale: false
            color: editBtnMouse.containsMouse ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
          }

          MouseArea {
            id: editBtnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.editBuffer = message.content;
              root.isEditing = true;
            }

            ToolTip.visible: containsMouse
            ToolTip.text: pluginApi?.tr("chat.edit") ?? "Edit"
          }
        }
      }

      // ---------------------------------------------------------
      // Bubble Content
      // ---------------------------------------------------------
      ColumnLayout {
        id: contentCol
        z: 2

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.bubblePadding

        spacing: root.theme.marginM

        // Replies are Markdown that can carry images (shared owner).
        NImageText {
          tooltipApi: root.pluginApi
          Layout.maximumWidth: bubbleRect.Layout.maximumWidth - (root.bubblePadding * 2)
          Layout.fillWidth: true
          wrapMode: TextEdit.Wrap

          visible: !root.isEditing
          text: message.content
          format: message.role === "assistant" ? "markdown" : "plain"
          selectByMouse: true

          color: root.theme.mOnSurface
          // Replicate NText font scaling logic for consistency
          pointSize: root.theme.fontSizeM
          fontWeight: root.theme.fontWeightMedium

          selectionColor: root.theme.mPrimary

          onLinkActivated: link => Qt.openUrlExternally(link)
        }

        // Edit Area
        ColumnLayout {
          visible: root.isEditing
          Layout.fillWidth: true
          spacing: root.theme.marginS

          TextArea {
            id: editArea
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(80, contentHeight + 20)
            text: root.editBuffer
            wrapMode: TextEdit.Wrap
            focus: root.isEditing

            color: root.theme.mOnSurface
            background: Rectangle {
              color: root.theme.mSurface
              radius: root.theme.radiusS
              border.width: 1
              border.color: editArea.activeFocus ? root.theme.mPrimary : "transparent"
            }
          }

          RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: root.theme.marginS

            NButton {
              text: pluginApi?.tr("chat.save")
              backgroundColor: root.theme.mPrimary
              textColor: root.theme.mOnPrimary
              hoverColor: Qt.lighter(root.theme.mPrimary, 1.2)
              textHoverColor: root.theme.mOnPrimary
              onClicked: {
                root.isEditing = false;
                if (editArea.text !== message.content) {
                  root.editRequested(message.id, editArea.text);
                }
              }
            }

            NButton {
              text: pluginApi?.tr("chat.cancel")
              backgroundColor: root.theme.mSurface
              textColor: root.theme.mOnSurface
              hoverColor: Qt.lighter(root.theme.mSurface, 1.3)
              textHoverColor: root.theme.mOnSurface
              onClicked: root.isEditing = false
            }
          }
        }

        // Assistant Buttons (Bottom)
        RowLayout {
          visible: message.role === "assistant" && !message.isStreaming
          spacing: root.theme.marginS
          Layout.alignment: Qt.AlignLeft

          // Copy Button
          Rectangle {
            width: 28
            height: 28
            radius: 4
            color: copyMouse.containsMouse ? root.theme.mSurfaceVariant : "transparent"

            AtmoIcon {
              anchors.centerIn: parent
              icon: "copy"
              pointSize: root.theme.fontSizeM
              applyUiScale: false
              color: copyMouse.containsMouse ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
            }

            MouseArea {
              id: copyMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.copyRequested(message.content)
              ToolTip.visible: containsMouse
              ToolTip.text: pluginApi?.tr("chat.copy") ?? "Copy"
            }
          }

          // Regenerate Button
          Rectangle {
            width: 28
            height: 28
            radius: 4
            color: regenMouse.containsMouse ? root.theme.mSurfaceVariant : "transparent"

            AtmoIcon {
              anchors.centerIn: parent
              icon: "refresh"
              pointSize: root.theme.fontSizeM
              applyUiScale: false
              color: regenMouse.containsMouse ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
            }

            MouseArea {
              id: regenMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.regenerateRequested()
              ToolTip.visible: containsMouse
              ToolTip.text: pluginApi?.tr("chat.regenerate") ?? "Regenerate"
            }
          }
        }
      }
    }

    // ---------------------------------------------------------
    // Right Side Items (User Avatar & Spacer for Assistant)
    // ---------------------------------------------------------

    Item {
      visible: message.role === "assistant"
      Layout.fillWidth: true
    }

    AtmoIcon {
      Layout.alignment: Qt.AlignTop
      visible: message.role === "user"
      icon: "user"
      color: root.theme.mOnSurfaceVariant
      pointSize: root.theme.fontSizeL
      applyUiScale: false
    }
  }
}
