import QtQuick
import QtQuick.Layouts
import qs.Widgets
import qs.Services.System
import "TooltipSide.js" as TooltipSide

Item {
    property var theme
    id: root

    property var tooltipApi: null
    property string presentationIdentity: ""
    property string baseIcon
    property string checkedIcon: ""
    readonly property string icon: root.checked ? (checkedIcon === "" ? root.baseIcon + "-filled" : checkedIcon) : baseIcon
    property string title
    property string description
    property string tooltip
    property bool checked

    signal toggled(bool checked)

    width: ListView.view.width
    height: 64 * root.theme.uiScaleRatio

    MouseArea {
        id: mouseArea
        hoverEnabled: true
        anchors.fill: parent

        onEntered: {
            root.tooltipApi?.showTooltip?.(root, root.tooltip, {
                side: TooltipSide.oppositeBarEdge(root.tooltipApi?.globalBarEdge)
            });
        }

        onExited: {
            root.tooltipApi?.hideTooltip?.(root);
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: root.theme.marginM

        AtmoIcon {
            icon: root.icon
            pointSize: root.theme.fontSizeXXL
            Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: root.theme.marginS

            NText {
                text: root.title
                font.weight: root.theme.fontWeightBold
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            NText {
                text: root.description
                color: root.theme.mOnSurfaceVariant
                pointSize: root.theme.fontSizeS
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        NToggle {
            checked: root.checked
            onToggled: checked => root.toggled(checked)
            Layout.alignment: Qt.AlignVCenter
        }
    }
}
