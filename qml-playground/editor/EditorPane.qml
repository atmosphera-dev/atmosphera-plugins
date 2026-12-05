pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "Documents.js" as Documents

Item {
  id: root

  required property var theme
  required property var tr
  required property bool hasWorkspacePlugins
  required property var tabs
  required property int openedIndex
  required property var fileList
  required property var isDirty
  required property string draftStatus
  required property bool canApply
  required property var diagnostic
  required property var libraryCatalog
  required property var libraryStatus
  required property var libraryActions
  required property var conflictActions
  required property var detachedFeedback
  property bool libraryOpen: false
  property var conflictSession: null
  readonly property var conflictStatus: conflictSession ? libraryStatus(conflictSession.key) : null
  readonly property var document: tabs[openedIndex] ?? null
  readonly property real uiScale: theme.uiScaleRatio
  signal tabRequested(string key, string file)
  signal tabClosed(var request)
  signal textEdited(var request, string text)
  signal applyRequested()
  signal filesRequested()
  signal filesDismissed()
  signal fileRequested(string file)
  signal newFileRequested(string file)
  signal deleteFileRequested(string file)

  objectName: "playgroundEditorPane"

  function openLibrary() {
    root.filesDismissed();
    root.libraryOpen = true;
  }

  function dismissLibrary(returnFocus) {
    root.libraryOpen = false;
    if (returnFocus && libraryButton.visible)
      libraryButton.forceActiveFocus(Qt.TabFocusReason);
  }

  function refreshLibrary(key) {
    library.refreshRequested(key);
  }

  function openConflict(key, name) {
    const current = root.libraryStatus(key).conflict;
    if (!current)
      return;
    root.dismissLibrary(false);
    root.conflictSession = {key, name, tip: current.incomingTip};
  }

  function dismissConflict(returnFocus) {
    root.conflictSession = null;
    if (returnFocus && libraryButton.visible)
      libraryButton.forceActiveFocus(Qt.TabFocusReason);
  }

  ColumnLayout {
    visible: !root.document && !root.conflictSession
    anchors.centerIn: parent
    width: Math.min(parent.width - 2 * root.theme.margin2S, 460 * root.uiScale)
    spacing: root.theme.marginXL

    Image {
      Layout.alignment: Qt.AlignHCenter
      Layout.preferredWidth: Math.min(300 * root.uiScale, parent.width)
      Layout.preferredHeight: 200 * root.uiScale
      fillMode: Image.PreserveAspectFit
      source: Qt.resolvedUrl("workspace-guide.svg")
    }

    Text {
      Layout.fillWidth: true
      text: root.tr("editor.hero-title")
      horizontalAlignment: Text.AlignHCenter
      elide: Text.ElideRight
      color: root.theme.mOnSurface
      font.pixelSize: 24 * root.uiScale
      font.weight: root.theme.fontWeightSemiBold
    }

    Text {
      Layout.fillWidth: true
      objectName: "playgroundHeroSubtitle"
      text: root.tr(root.hasWorkspacePlugins ? "editor.hero-pick" : "editor.hero-empty")
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
      color: root.theme.mOnSurfaceVariant
      font.pixelSize: 15 * root.uiScale
    }
  }

  ColumnLayout {
    anchors.fill: parent
    visible: !root.conflictSession
    spacing: 0

    RowLayout {
      id: toolsBand
      objectName: "playgroundEditorTools"
      Layout.fillWidth: true
      Layout.fillHeight: false
      Layout.preferredHeight: 44 * root.uiScale
      spacing: 0
      readonly property real filesEnd: filesButton.x + filesButton.width

      ListView {
        id: tabsView

        objectName: "playgroundSourceTabs"
        Layout.fillWidth: true
        Layout.fillHeight: true
        // The tab viewport follows the tool controls' natural row height.
        Layout.preferredHeight: 0
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        orientation: ListView.Horizontal
        leftMargin: root.theme.marginS
        rightMargin: root.theme.marginS
        model: root.tabs.length
        currentIndex: root.openedIndex
        onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

        delegate: ColumnLayout {
          id: tabRow

          required property int index
          readonly property var row: root.tabs[index]
          readonly property bool selected: root.openedIndex === index
          height: tabsView.height
          width: Math.max(0, Math.min(implicitWidth, tabsView.width - 2 * root.theme.marginS))
          spacing: 0

          RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            Button {
              id: tabButton

              readonly property bool engaged: hovered || down
              objectName: "playgroundSourceTab"
              Layout.fillWidth: true
              Layout.fillHeight: true
              leftPadding: root.theme.marginL
              rightPadding: root.theme.marginS
              text: tabRow.row ? Documents.label(root.tabs, tabRow.row) : ""
              hoverEnabled: true
              Accessible.role: Accessible.PageTab
              Accessible.selected: tabRow.selected
              onClicked: if (tabRow.row) root.tabRequested(tabRow.row.key, tabRow.row.file)

              contentItem: RowLayout {
                spacing: root.theme.marginS

                Rectangle {
                  Layout.preferredWidth: 8 * root.uiScale
                  Layout.preferredHeight: Layout.preferredWidth
                  radius: width / 2
                  visible: !!tabRow.row && root.isDirty(tabRow.row)
                  color: root.theme.mStandout
                }

                Text {
                  Layout.fillWidth: true
                  text: tabButton.text
                  elide: Text.ElideRight
                  color: tabButton.engaged ? root.theme.mOnHover : root.theme.mOnSurface
                  font.pixelSize: 13 * root.uiScale
                  font.weight: tabRow.selected ? root.theme.fontWeightSemiBold : root.theme.fontWeightMedium
                }
              }

              background: Rectangle {
                color: tabButton.engaged ? root.theme.mHover : "transparent"
                border.color: root.theme.mPrimary
                border.width: tabButton.visualFocus ? root.theme.borderS : 0
              }
            }

            WindowIconButton {
              objectName: "playgroundCloseTab"
              theme: root.theme
              iconName: "x"
              label: root.tr("editor.close-file", {file: tabRow.row?.file ?? ""})
              onClicked: if (tabRow.row) root.tabClosed(tabRow.row.request)
            }
          }

          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 2 * root.theme.borderS
            color: tabRow.selected ? root.theme.mPrimary : "transparent"
          }
        }
      }

      EditorAction {
        id: filesButton
        objectName: "playgroundFilesButton"
        visible: root.hasWorkspacePlugins
        Layout.alignment: Qt.AlignVCenter
        Layout.rightMargin: root.theme.marginS
        theme: root.theme
        text: root.tr("editor.files")
        iconName: "files"
        ink: root.fileList ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
        onClicked: {
          root.dismissLibrary(false);
          root.filesRequested();
        }
      }

      EditorAction {
        id: libraryButton
        objectName: "playgroundLibraryButton"
        Layout.alignment: Qt.AlignVCenter
        Layout.rightMargin: root.theme.marginS
        theme: root.theme
        text: root.tr("library.title")
        iconName: "book"
        ink: root.libraryOpen ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
        onClicked: root.libraryOpen ? root.dismissLibrary(true) : root.openLibrary()
      }
    }

    Rectangle {
      visible: toolsBand.visible
      Layout.fillWidth: true
      Layout.preferredHeight: root.theme.borderS
      color: root.theme.mOutline
    }

    Item {
      id: body
      Layout.fillWidth: true
      Layout.fillHeight: true

      ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Text {
          objectName: "playgroundDiagnostic"
          Layout.fillWidth: true
          Layout.margins: root.theme.marginL
          visible: !!root.document && !!root.diagnostic
          text: root.diagnostic ? root.tr(root.diagnostic.line ? "editor.error-location" : "editor.error-file", {
            file: root.diagnostic.relativeFile, line: root.diagnostic.line, column: root.diagnostic.column ?? "-",
            message: root.diagnostic.message}) : ""
          elide: Text.ElideRight
          color: root.theme.mError
          font.pixelSize: root.theme.fontSizeS
        }

        Item {
          Layout.fillWidth: true
          Layout.fillHeight: true

          CodeEditor {
            anchors.fill: parent
            theme: root.theme
            visible: root.document?.text !== undefined
            sourceText: root.document?.text ?? ""
            diagnostic: root.diagnostic?.relativeFile === root.document?.file ? root.diagnostic : null
            onTextEdited: text => root.textEdited(root.document?.request, text)
          }

          Text {
            anchors.centerIn: parent
            width: Math.max(0, parent.width - 2 * root.theme.marginL)
            visible: !!root.document && root.document.text === undefined
            text: root.tr(root.document?.failed ? "editor.source-unavailable" : "editor.source-loading")
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: root.theme.mOnSurfaceVariant
            font.pixelSize: 15 * root.uiScale
          }
        }
      }

      LibraryDrawer {
        id: library
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: Math.min(440 * root.uiScale, parent.width)
        visible: root.libraryOpen
        theme: root.theme
        tr: root.tr
        catalog: root.libraryCatalog
        statusFor: root.libraryStatus
        actions: root.libraryActions
        detachedFeedback: root.detachedFeedback
        onDismissed: root.dismissLibrary(true)
        onConflictRequested: (key, name) => root.openConflict(key, name)
      }
    }

    Rectangle {
      visible: footer.visible
      Layout.fillWidth: true
      Layout.preferredHeight: root.theme.borderS
      color: root.theme.mOutline
    }

    RowLayout {
      id: footer
      objectName: "playgroundDraftFooter"
      visible: !!root.document && !!root.draftStatus
      Layout.fillWidth: true
      Layout.preferredHeight: 60 * root.uiScale - root.theme.borderS
      Layout.leftMargin: root.theme.marginXL
      Layout.rightMargin: root.theme.marginXL
      spacing: root.theme.marginM

      RowLayout {
        id: status
        Layout.fillWidth: true
        spacing: root.theme.margin2S
        readonly property bool showingDraft: root.draftStatus === "editor.draft-live"

        Text {
          objectName: "playgroundDraftStatus"
          Layout.fillWidth: !status.showingDraft
          Layout.minimumWidth: 0
          text: footer.visible ? root.tr(status.showingDraft ? "editor.draft-not-applied" : root.draftStatus) : ""
          elide: Text.ElideRight
          color: root.theme.mStandout
          font.pixelSize: 13 * root.uiScale
          font.weight: root.theme.fontWeightMedium
        }

        Text {
          objectName: "playgroundDraftDetail"
          Layout.fillWidth: true
          visible: status.showingDraft
          text: root.tr("editor.draft-live")
          elide: Text.ElideRight
          color: root.theme.mOnSurfaceVariant
          font.pixelSize: 13 * root.uiScale
        }
      }

      EditorAction {
        objectName: "playgroundApply"
        theme: root.theme
        emphasized: true
        text: root.tr("editor.apply")
        enabled: root.canApply
        onClicked: root.applyRequested()
      }
    }
  }

  FilesPopup {
    parent: toolsBand
    x: toolsBand.filesEnd - width
    y: toolsBand.height
    paneWidthLimit: toolsBand.filesEnd
    paneHeightLimit: body.height
    theme: root.theme
    tr: root.tr
    list: root.fileList
    onDismissed: root.filesDismissed()
    onReadRequested: file => root.fileRequested(file)
    onNewRequested: file => root.newFileRequested(file)
    onDeleteRequested: file => root.deleteFileRequested(file)
    onClosed: if (filesButton.visible && filesButton.enabled) filesButton.forceActiveFocus(Qt.TabFocusReason)
  }
  Loader {
    anchors.fill: parent
    active: !!root.conflictSession
    sourceComponent: ConflictEditor {
      theme: root.theme
      tr: root.tr
      session: root.conflictSession
      status: root.conflictStatus
      actions: root.conflictActions
      detachedFeedback: root.detachedFeedback
      onDismissed: root.dismissConflict(true)
    }
  }
}
