import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.Commons
import qs.Widgets

Item {
    readonly property var previewTheme: currentItem?.theme
    readonly property var theme: previewTheme ?? ({ mError: "transparent", mOnPrimary: "transparent", mOnSecondary: "transparent", mOnSurface: "transparent", mOnSurfaceVariant: "transparent", mPrimary: "transparent", mSecondary: "transparent", mSurfaceVariant: "transparent", baseWidgetSize: 0, fontSizeL: 1, fontSizeM: 1, fontSizeS: 1, fontSizeXS: 1, fontWeightBold: Font.Bold, marginL: 0, marginM: 0, marginS: 0, marginXS: 0, radiusM: 0, uiScaleRatio: 1 })
    visible: !!previewTheme
    id: root
    property var currentItem: null
    
    implicitHeight: contentArea.implicitHeight + root.theme.marginL * 2

    Item {
        id: contentArea
        anchors.fill: parent
        anchors.margins: root.theme.marginS
        
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.theme.marginS
            spacing: root.theme.marginS
            
            NScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                
                horizontalPolicy: ScrollBar.AlwaysOff 

                NText {
                    id: textItem
                    text: root.currentItem ? (root.currentItem.name || "") : ""
                    width: parent.width
                    wrapMode: Text.Wrap
                    font.pointSize: root.theme.fontSizeM
                    color: root.theme.mOnSurface
                    font.family: Settings.data.ui.fontFixed
                }
            }
        }
    }
}
