pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Services.UI
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true
  property real contentPreferredWidth: 500 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 680 * root.theme.uiScaleRatio

  anchors.fill: parent

  readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  readonly property var main: settingsConsumer
  readonly property bool configured: main?.isConfigured ?? false
  readonly property bool showHabits: pluginApi?.pluginSettings?.showHabits ?? false
  readonly property bool showChecklistItems: pluginApi?.pluginSettings?.showChecklistItems ?? false

  function closePanel() {
    if (pluginApi) pluginApi.withCurrentScreen(s => pluginApi.closePanel(s))
  }

  function captureFeedback() {
    const api = pluginApi, origin = root;
    return request => { if (origin) api?.showToast?.(origin, request); };
  }

  function relativeUpdateText() {
    if (!main?.lastFetchTimestamp) return "Not synced yet"
    var age = Math.floor(Date.now() / 1000) - main.lastFetchTimestamp
    var minutes = Math.floor(age / 60)
    if (minutes < 1) return "Updated just now"
    if (minutes < 60) return "Updated " + minutes + "m ago"
    var hours = Math.floor(minutes / 60)
    return "Updated " + hours + "h ago"
  }

  function clamp(value, min, max) {
    return Math.max(min, Math.min(max, value))
  }

  function statRatio(value, maxValue) {
    var max = Number(maxValue || 0)
    if (max <= 0) return 0
    return clamp(Number(value || 0) / max, 0, 1)
  }

  function hpRatio() {
    return statRatio(main?.stats?.hp || 0, main?.stats?.maxHealth || 50)
  }

  function xpRatio() {
    return statRatio(main?.stats?.exp || 0, main?.stats?.toNextLevel || 1)
  }

  function mpRatio() {
    return statRatio(main?.stats?.mp || 0, main?.stats?.maxMP || 1)
  }

  function mpText() {
    if (!main?.stats || main.stats.mp === undefined) return "-- MP"
    return Math.max(0, Math.round(main.stats.mp)) + " MP"
  }

  function classText() {
    var habitClass = main?.stats?.class || ""
    if (!habitClass) return ""
    return habitClass.charAt(0).toUpperCase() + habitClass.slice(1)
  }

  function taskToneColor(task) {
    var value = Number(task?.value || 0)
    if (task?.type === "todo") return root.theme.mTertiary
    if (value < -10) return root.theme.mError
    if (value < -1) return root.theme.mTertiary
    if (value < 1) return root.theme.mSecondary
    return root.theme.mPrimary
  }

  function taskToneLabel(task) {
    var value = Number(task?.value || 0)
    if (value < -10) return "high risk"
    if (value < -1) return "weak"
    if (value < 1) return "neutral"
    if (value < 5) return "steady"
    return "strong"
  }

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: root.theme.mSurface

    ColumnLayout {
      anchors.fill: parent
      anchors.margins: root.theme.marginM
      spacing: root.theme.marginM

      RowLayout {
        id: headerContent
        Layout.fillWidth: true
        spacing: root.theme.marginM

        ColumnLayout {
          Layout.preferredWidth: 128 * root.theme.uiScaleRatio
          spacing: root.theme.marginS

          Rectangle {
            id: avatarFrame
            Layout.preferredWidth: 112 * root.theme.uiScaleRatio
            Layout.preferredHeight: 116 * root.theme.uiScaleRatio
            radius: root.theme.radiusS
            color: Qt.alpha(root.theme.mPrimary, 0.24)
            border.color: root.theme.mPrimary
            border.width: root.theme.uiScaleRatio * 2

            HabiticaAvatar {
              id: avatarImage
              anchors.fill: parent
              anchors.margins: 0
              user: root.main?.user || ({})
              stats: root.main?.stats || ({})
            }

            AtmoIcon {
              anchors.centerIn: parent
              visible: !avatarImage.hasAvatarData
              icon: "sword"
              pointSize: root.theme.fontSizeXXL * 1.6
              color: root.theme.mPrimary
            }
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginS

            AtmoIcon {
              icon: "sword"
              pointSize: root.theme.fontSizeL
              color: root.theme.mPrimary
            }

            NText {
              Layout.fillWidth: true
              text: root.configured ? root.main.levelText().replace("Level", "Lv.") + (root.classText() ? " " + root.classText() : "") : "Lv. --"
              pointSize: root.theme.fontSizeS
              font.weight: Font.Bold
              color: root.theme.mOnSurface
              elide: Text.ElideRight
            }
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginS

          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginS

            NText {
              Layout.fillWidth: true
              text: root.configured ? root.main.displayName() : "Habitica"
              pointSize: root.theme.fontSizeXL
              font.weight: Font.Bold
              color: root.theme.mOnSurface
              elide: Text.ElideRight
            }

            AtmoIconButton {
              tooltipApi: root.pluginApi
              icon: "refresh"
              enabled: root.configured && !root.main?.isLoading && !root.main?.isScoring
              tooltipText: pluginApi?.tr("panel.refreshTooltip")
              baseSize: root.theme.baseWidgetSize * 0.85
              onClicked: root.main.refresh()
            }

            AtmoIconButton {
              tooltipApi: root.pluginApi
              icon: "x"
              tooltipText: pluginApi?.tr("panel.closeTooltip")
              baseSize: root.theme.baseWidgetSize * 0.85
              onClicked: root.closePanel()
            }
          }

          StatBar {
            theme: root.theme
            Layout.fillWidth: true
            label: pluginApi?.tr("panel.health")
            value: root.main?.hpText() || "--"
            ratio: root.hpRatio()
            fillColor: root.theme.mError
          }

          StatBar {
            theme: root.theme
            Layout.fillWidth: true
            label: pluginApi?.tr("panel.experience")
            value: root.main?.xpText() || "--"
            ratio: root.xpRatio()
            fillColor: root.theme.mPrimary
          }

          StatBar {
            theme: root.theme
            Layout.fillWidth: true
            label: pluginApi?.tr("panel.mana")
            value: root.mpText()
            ratio: root.mpRatio()
            fillColor: root.theme.mSecondary
            visible: root.main?.stats?.mp !== undefined
          }

          RowLayout {
            Layout.fillWidth: true
            visible: root.configured
            spacing: root.theme.marginL

            CurrencyPill {
              theme: root.theme
              icon: "coin"
              value: root.main?.goldText().replace(" gold", "") || "--"
              colorKey: root.theme.mTertiary
            }

            Item { Layout.fillWidth: true }

            NText {
              text: root.relativeUpdateText()
              pointSize: root.theme.fontSizeXS
              color: root.theme.mOnSurfaceVariant
            }
          }
        }
      }

      Rectangle {
        visible: root.main?.hasError ?? false
        Layout.fillWidth: true
        implicitHeight: errorText.implicitHeight + root.theme.marginM * 2
        radius: root.theme.radiusM
        color: Qt.alpha(root.theme.mError, 0.12)
        border.color: root.theme.mError
        border.width: root.theme.uiScaleRatio

        NText {
          id: errorText
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          text: root.main?.errorMessage || ""
          color: root.theme.mError
          pointSize: root.theme.fontSizeS
          wrapMode: Text.Wrap
        }
      }

      NScrollView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        horizontalPolicy: ScrollBar.AlwaysOff
        verticalPolicy: ScrollBar.AsNeeded
        reserveScrollbarSpace: false
        gradientColor: root.theme.mSurface

        ColumnLayout {
          width: parent.width
          spacing: root.theme.marginM

          EmptyState {
            theme: root.theme
            visible: !root.configured
            Layout.fillWidth: true
            icon: "user-circle"
            title: pluginApi?.tr("panel.credentialsRequired")
            description: pluginApi?.tr("panel.credentialsDescription")
          }

          EmptyState {
            theme: root.theme
            visible: root.configured && root.main?.isLoading && (root.main?.visibleDailies.length || 0) === 0 && (root.main?.visibleTodos.length || 0) === 0
            Layout.fillWidth: true
            icon: "loader"
            title: pluginApi?.tr("panel.loadingTitle")
            description: pluginApi?.tr("panel.loadingDescription")
          }

          TaskSection {
            theme: root.theme
            visible: root.configured
            Layout.fillWidth: true
            title: pluginApi?.tr("panel.today")
            emptyText: pluginApi?.tr("panel.noDailies")
            tasks: root.main?.visibleDailies || []
            kind: "daily"
            main: root.main
            showChecklistItems: root.showChecklistItems
          }

          TaskSection {
            theme: root.theme
            visible: root.configured
            Layout.fillWidth: true
            title: pluginApi?.tr("panel.todos")
            emptyText: pluginApi?.tr("panel.noTodos")
            tasks: root.main?.visibleTodos || []
            kind: "todo"
            main: root.main
            showChecklistItems: root.showChecklistItems
          }

          TaskSection {
            theme: root.theme
            visible: root.configured && root.showHabits
            Layout.fillWidth: true
            title: pluginApi?.tr("panel.habits")
            emptyText: pluginApi?.tr("panel.noHabits")
            tasks: root.main?.visibleHabits || []
            kind: "habit"
            main: root.main
            showChecklistItems: false
          }
        }
      }
    }
  }

  component StatBar: Rectangle {
    id: themeStatBar
    property var theme
    property string label
    property string value: ""
    property real ratio: 0
    property color fillColor: themeStatBar.theme.mPrimary

    implicitHeight: statLayout.implicitHeight + themeStatBar.theme.marginXS * 2
    radius: themeStatBar.theme.radiusS
    color: "transparent"

    ColumnLayout {
      id: statLayout
      anchors.fill: parent
      anchors.margins: themeStatBar.theme.marginXS
      spacing: themeStatBar.theme.marginXS

      RowLayout {
        Layout.fillWidth: true
        spacing: themeStatBar.theme.marginS

        NText {
          Layout.fillWidth: true
          text: value
          pointSize: themeStatBar.theme.fontSizeS
          font.weight: Font.Bold
          color: themeStatBar.theme.mOnSurface
          elide: Text.ElideRight
        }

        NText {
          text: label
          pointSize: themeStatBar.theme.fontSizeXS
          font.weight: Font.Bold
          color: themeStatBar.theme.mOnSurfaceVariant
        }
      }

      Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 8 * themeStatBar.theme.uiScaleRatio
        radius: height / 2
        color: Qt.alpha(themeStatBar.theme.mOnSurface, 0.12)
        clip: true

        Rectangle {
          anchors.left: parent.left
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          width: parent.width * Math.max(0, Math.min(1, ratio))
          radius: parent.radius
          color: fillColor

          Behavior on width {
            NumberAnimation {
              duration: themeStatBar.theme.animationNormal
              easing.type: Easing.OutCubic
            }
          }
        }
      }
    }
  }

  component CurrencyPill: RowLayout {
    property var theme
    id: currencyRoot

    property string icon: ""
    property string value: ""
    property color colorKey: currencyRoot.theme.mPrimary

    spacing: currencyRoot.theme.marginXS

    Rectangle {
      Layout.preferredWidth: 22 * currencyRoot.theme.uiScaleRatio
      Layout.preferredHeight: 22 * currencyRoot.theme.uiScaleRatio
      radius: width / 2
      color: Qt.alpha(colorKey, 0.18)

      AtmoIcon {
        anchors.centerIn: parent
        icon: currencyRoot.icon
        pointSize: currencyRoot.theme.fontSizeS
        color: currencyRoot.colorKey
      }
    }

    NText {
      text: value
      pointSize: currencyRoot.theme.fontSizeS
      font.weight: Font.Bold
      color: currencyRoot.colorKey
    }
  }

  component EmptyState: NBox {
    property var theme
    id: emptyRoot

    property string icon: "info-circle"
    property string title: ""
    property string description

    implicitHeight: emptyLayout.implicitHeight + emptyRoot.theme.marginL

    ColumnLayout {
      id: emptyLayout
      anchors.fill: parent
      anchors.margins: emptyRoot.theme.marginM
      spacing: emptyRoot.theme.marginS

      AtmoIcon {
        Layout.alignment: Qt.AlignHCenter
        icon: emptyRoot.icon
        pointSize: emptyRoot.theme.fontSizeXXL
        color: emptyRoot.theme.mOnSurfaceVariant
      }

      NText {
        Layout.alignment: Qt.AlignHCenter
        text: emptyRoot.title
        pointSize: emptyRoot.theme.fontSizeM
        font.weight: Font.Bold
        color: emptyRoot.theme.mOnSurface
      }

      NText {
        Layout.fillWidth: true
        text: emptyRoot.description
        pointSize: emptyRoot.theme.fontSizeS
        color: emptyRoot.theme.mOnSurfaceVariant
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
      }
    }
  }

  component TaskSection: ColumnLayout {
    id: themeTaskSection
    property var theme
    property string title: ""
    property string emptyText: ""
    property var tasks: []
    property string kind: ""
    property var main: null
    property bool showChecklistItems: false

    spacing: themeTaskSection.theme.marginS

    RowLayout {
      Layout.fillWidth: true

      NText {
        text: title
        pointSize: themeTaskSection.theme.fontSizeS
        font.weight: Font.Bold
        color: themeTaskSection.theme.mSecondary
      }

      Item { Layout.fillWidth: true }

      Rectangle {
        implicitWidth: countText.implicitWidth + themeTaskSection.theme.marginS * 2
        implicitHeight: countText.implicitHeight + themeTaskSection.theme.marginXS * 2
        radius: implicitHeight / 2
        color: Qt.alpha(themeTaskSection.theme.mSecondary, 0.14)

        NText {
          id: countText
          anchors.centerIn: parent
          text: tasks.length.toString()
          pointSize: themeTaskSection.theme.fontSizeXS
          font.weight: Font.Bold
          color: themeTaskSection.theme.mSecondary
        }
      }
    }

    NBox {
      visible: tasks.length === 0
      Layout.fillWidth: true
      implicitHeight: emptyLabel.implicitHeight + themeTaskSection.theme.marginL

      NText {
        id: emptyLabel
        anchors.centerIn: parent
        text: emptyText
        pointSize: themeTaskSection.theme.fontSizeS
        color: themeTaskSection.theme.mOnSurfaceVariant
      }
    }

    Repeater {
      model: tasks

      Rectangle {
        id: taskCard
        required property var modelData
        Layout.fillWidth: true
        implicitHeight: taskContent.implicitHeight + themeTaskSection.theme.marginM * 2
        radius: themeTaskSection.theme.radiusM
        color: taskMouse.containsMouse ? Qt.alpha(root.taskToneColor(taskCard.task), 0.12) : themeTaskSection.theme.mSurface
        border.color: Qt.alpha(root.taskToneColor(taskCard.task), taskMouse.containsMouse ? 0.42 : 0.22)
        border.width: themeTaskSection.theme.uiScaleRatio

        property var task: modelData
        property string taskId: task?.id || task?._id || ""
        property color toneColor: root.taskToneColor(task)

        Behavior on color {
          ColorAnimation {
            duration: themeTaskSection.theme.animationFast
          }
        }

        Rectangle {
          id: controlRail
          anchors.left: parent.left
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          width: 52 * themeTaskSection.theme.uiScaleRatio
          radius: themeTaskSection.theme.radiusM
          color: Qt.alpha(taskCard.toneColor, 0.82)

          Rectangle {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: parent.radius
            color: parent.color
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            anchors.centerIn: parent
            visible: kind !== "habit"
            enabled: main && !main.isScoring
            icon: taskCard.task?.completed ? "check-check" : "check"
            tooltipText: pluginApi?.tr("panel.complete")
            baseSize: themeTaskSection.theme.baseWidgetSize * 0.78
            colorBg: Qt.alpha(themeTaskSection.theme.mSurface, 0.78)
            colorFg: taskCard.toneColor
            colorBgHover: themeTaskSection.theme.mHover
            colorFgHover: themeTaskSection.theme.mOnHover
            onClicked: main.completeTask(taskCard.task, root.captureFeedback())
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            anchors.centerIn: parent
            visible: kind === "habit" && !(taskCard.task?.up ?? true)
            enabled: false
            icon: "plus"
            tooltipText: pluginApi?.tr("panel.scoreUpDisabled")
            baseSize: themeTaskSection.theme.baseWidgetSize * 0.78
            colorBg: Qt.alpha(themeTaskSection.theme.mSurface, 0.26)
            colorFg: Qt.alpha(themeTaskSection.theme.mOnSurface, 0.42)
          }

          ColumnLayout {
            anchors.centerIn: parent
            visible: kind === "habit" && (taskCard.task?.up ?? true)
            spacing: themeTaskSection.theme.marginXS

            AtmoIconButton {
              tooltipApi: root.pluginApi
              visible: taskCard.task?.up ?? true
              enabled: main && !main.isScoring
              icon: "plus"
              tooltipText: pluginApi?.tr("panel.scoreUp")
              baseSize: themeTaskSection.theme.baseWidgetSize * 0.58
              colorBg: Qt.alpha(themeTaskSection.theme.mSurface, 0.78)
              colorFg: taskCard.toneColor
              colorBgHover: themeTaskSection.theme.mHover
              colorFgHover: themeTaskSection.theme.mOnHover
              onClicked: main.scoreHabit(taskCard.task, "up", root.captureFeedback())
            }

          }
        }

        Rectangle {
          id: rightControlRail
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          width: kind === "habit" ? 52 * themeTaskSection.theme.uiScaleRatio : 0
          visible: kind === "habit"
          radius: themeTaskSection.theme.radiusM
          color: (taskCard.task?.down ?? false) ? Qt.alpha(taskCard.toneColor, 0.82) : Qt.alpha(themeTaskSection.theme.mOnSurfaceVariant, 0.18)

          Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: parent.radius
            color: parent.color
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            anchors.centerIn: parent
            enabled: main && !main.isScoring && (taskCard.task?.down ?? false)
            icon: "minus"
            tooltipText: (taskCard.task?.down ?? false) ? pluginApi?.tr("panel.scoreDown") : pluginApi?.tr("panel.scoreDownDisabled")
            baseSize: themeTaskSection.theme.baseWidgetSize * 0.78
            colorBg: Qt.alpha(themeTaskSection.theme.mSurface, enabled ? 0.78 : 0.16)
            colorFg: enabled ? taskCard.toneColor : Qt.alpha(themeTaskSection.theme.mOnSurface, 0.42)
            colorBgHover: themeTaskSection.theme.mHover
            colorFgHover: themeTaskSection.theme.mOnHover
              onClicked: main.scoreHabit(taskCard.task, "down", root.captureFeedback())
          }
        }

        MouseArea {
          id: taskMouse
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.NoButton
        }

        ColumnLayout {
          id: taskContent
          anchors.fill: parent
          anchors.leftMargin: controlRail.width + themeTaskSection.theme.marginM
          anchors.rightMargin: (rightControlRail.visible ? rightControlRail.width : 0) + themeTaskSection.theme.marginM
          anchors.topMargin: themeTaskSection.theme.marginM
          anchors.bottomMargin: themeTaskSection.theme.marginM
          spacing: themeTaskSection.theme.marginS

          RowLayout {
            Layout.fillWidth: true
            spacing: themeTaskSection.theme.marginS

            ColumnLayout {
              Layout.fillWidth: true
              spacing: themeTaskSection.theme.uiScaleRatio * 2

              NText {
                Layout.fillWidth: true
                text: taskCard.task?.text || pluginApi?.tr("panel.untitledTask")
                pointSize: themeTaskSection.theme.fontSizeS
                font.weight: Font.Medium
                color: themeTaskSection.theme.mOnSurface
                wrapMode: Text.Wrap
              }

              NText {
                Layout.fillWidth: true
                visible: (taskCard.task?.notes || "") !== "" || (main?.taskSummary(taskCard.task) || "") !== ""
                text: (main?.taskSummary(taskCard.task) || "") || taskCard.task.notes
                pointSize: themeTaskSection.theme.fontSizeXS
                color: themeTaskSection.theme.mOnSurfaceVariant
                elide: Text.ElideRight
              }
            }

            Rectangle {
              implicitWidth: toneText.implicitWidth + themeTaskSection.theme.marginS * 2
              implicitHeight: toneText.implicitHeight + themeTaskSection.theme.marginXS * 2
              radius: implicitHeight / 2
              color: Qt.alpha(taskCard.toneColor, 0.14)

              NText {
                id: toneText
                anchors.centerIn: parent
                text: root.taskToneLabel(taskCard.task)
                pointSize: themeTaskSection.theme.fontSizeXS
                color: taskCard.toneColor
              }
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            visible: showChecklistItems && taskCard.task?.checklist && taskCard.task.checklist.length > 0
            spacing: themeTaskSection.theme.uiScaleRatio * 2

            Repeater {
              model: taskCard.task?.checklist || []

              RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: themeTaskSection.theme.marginXS

                AtmoIconButton {
                  tooltipApi: root.pluginApi
                  enabled: main && !main.isScoring
                  icon: modelData.completed ? "checkbox" : "square"
                  tooltipText: pluginApi?.tr("panel.toggleChecklist")
                  baseSize: themeTaskSection.theme.baseWidgetSize * 0.55
                  onClicked: main.scoreChecklistItem(taskCard.task, modelData, root.captureFeedback())
                }

                NText {
                  Layout.fillWidth: true
                  text: modelData.text || ""
                  pointSize: themeTaskSection.theme.fontSizeXS
                  color: modelData.completed ? themeTaskSection.theme.mOnSurfaceVariant : themeTaskSection.theme.mOnSurface
                  font.strikeout: modelData.completed
                  elide: Text.ElideRight
                }
              }
            }
          }
        }
      }
    }
  }
}
