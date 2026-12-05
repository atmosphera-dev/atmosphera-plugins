import QtQuick
import QtQuick.Layouts
import qs.Widgets

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    property var screen: null
    
    readonly property var mainWidget: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

    property real contentPreferredWidth: 260 * root.theme.uiScaleRatio
    property real contentPreferredHeight: 180 * root.theme.uiScaleRatio
    
    readonly property var geometryPlaceholder: mainLayout
    readonly property bool allowAttach: true

    anchors.fill: parent

    ColumnLayout {
        id: mainLayout
        anchors.centerIn: parent
        spacing: root.theme.marginM

        // ===== Grid controls override =====
        Rectangle {
            id: controlCapsule
            Layout.preferredWidth: root.contentPreferredWidth - (root.theme.marginM * 2)
            Layout.preferredHeight: 140 * root.theme.uiScaleRatio
            color: root.theme.mSurfaceVariant
            radius: root.theme.radiusM
            border.color: root.theme.capsuleBorderColor
            border.width: root.theme.capsuleBorderWidth

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: root.theme.marginM
                spacing: root.theme.marginS

                NText {
                    text: pluginApi?.tr("popup.title")
                    font.weight: Font.Bold
                    pointSize: root.theme.fontSizeS
                    color: root.theme.mOnSurface
                    Layout.alignment: Qt.AlignHCenter
                }

                GridLayout {
                    columns: 4
                    rowSpacing: root.theme.marginS
                    columnSpacing: root.theme.marginS
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // Automatic & disengaged
                    SelectorButton {
                      theme: root.theme
                      text: pluginApi?.tr("popup.auto"); level: "auto"; Layout.columnSpan: 2; Layout.fillWidth: true }
                    SelectorButton {
                      theme: root.theme
                      text: pluginApi?.tr("popup.full-out"); level: "disengaged"; Layout.columnSpan: 2; Layout.fillWidth: true }

                    // Numeric steps
                    SelectorButton {
                      theme: root.theme
                      text: pluginApi?.tr("popup.level-0"); level: "0" }
                    SelectorButton {
                      theme: root.theme
                      text: pluginApi?.tr("popup.level-1"); level: "1" }
                    SelectorButton {
                      theme: root.theme
                      text: pluginApi?.tr("popup.level-2"); level: "2" }
                    SelectorButton {
                      theme: root.theme
                      text: pluginApi?.tr("popup.level-3"); level: "3" }
                    SelectorButton {
                      theme: root.theme
                      text: pluginApi?.tr("popup.level-4"); level: "4" }
                    SelectorButton {
                      theme: root.theme
                      text: pluginApi?.tr("popup.level-5"); level: "5" }
                    SelectorButton {
                      theme: root.theme
                      text: pluginApi?.tr("popup.level-6"); level: "6" }
                    SelectorButton {
                      theme: root.theme
                      text: pluginApi?.tr("popup.level-7"); level: "7" }
                }
            }
        }
    }

    component SelectorButton: MouseArea {
        id: themeSelectorButton
        property var theme
        property string text: ""
        property string level: ""
        
        readonly property bool isSelected: root.mainWidget?.fanLevel === level

        // Resolved color + neutral flag for the mode this button represents
        readonly property bool stateNeutral:
            level === (root.mainWidget?.levelOff ?? "0") ? (root.mainWidget?.level0IsNeutral ?? false)
            : level === (root.mainWidget?.levelAuto ?? "auto") ? (root.mainWidget?.autoIsNeutral ?? true)
            : (root.mainWidget?.activeIsNeutral ?? false)
        readonly property string stateColor:
            level === (root.mainWidget?.levelOff ?? "0") ? (root.mainWidget?.colorLevel0 ?? themeSelectorButton.theme.mError)
            : level === (root.mainWidget?.levelAuto ?? "auto") ? (root.mainWidget?.colorAuto ?? themeSelectorButton.theme.capsuleColor)
            : (root.mainWidget?.colorActive ?? themeSelectorButton.theme.mPrimary)

        implicitWidth: 52 * themeSelectorButton.theme.uiScaleRatio
        implicitHeight: 28 * themeSelectorButton.theme.uiScaleRatio
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        
        onClicked: {
            if (root.mainWidget) {
                root.mainWidget.setFanSpeed(level);
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: themeSelectorButton.theme.radiusS
            color: parent.isSelected ? parent.stateColor : themeSelectorButton.theme.mSurface
            opacity: parent.isSelected ? 1.0 : (parent.containsMouse ? 0.85 : 0.5)
        }

        NText {
            anchors.centerIn: parent
            text: parent.text
            font.weight: parent.isSelected ? Font.Bold : Font.Normal
            pointSize: themeSelectorButton.theme.fontSizeS
            color: (parent.isSelected && !parent.stateNeutral) ? themeSelectorButton.theme.mOnPrimary : themeSelectorButton.theme.mOnSurface
        }
    }
}
