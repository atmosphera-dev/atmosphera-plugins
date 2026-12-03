pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Widgets
import "../utils/utils.js" as U
import "../utils"
Item {
    id: root
    property var pluginApi: null
    property var mainInstance: null
    implicitWidth: parent?.width ?? 0
    implicitHeight: contentCol.implicitHeight
    readonly property var paletteColors: mainInstance?.paletteColors ?? []
    ToolProcess { id: clipProc }
    function _copy(text) {
        if (!text || text === "") return
        clipProc.exec({
            command: ["bash", "-c", "printf '%s' " + U.shellEscape(text) + " | wl-copy 2>/dev/null"]
        })
    }
    function clear() {
        if (mainInstance) {
            mainInstance.clearPaletteResult()
            mainInstance.activeTool = ""
        }
    }
    Column {
        id: contentCol
        width: parent.width
        spacing: Style.marginM
        Rectangle {
            visible: root.paletteColors.length === 0
            width: parent.width
            height: 36
            radius: Style.radiusM
            color: emptyPalBtn.containsMouse ? AtmoColor.mPrimary : AtmoColor.mSurface
            border.color: AtmoColor.mPrimary
            border.width: Style.capsuleBorderWidth
            Row {
                anchors.centerIn: parent
                spacing: Style.marginS
                AtmoIcon {
                    icon: "palette"
                    color: emptyPalBtn.containsMouse ? AtmoColor.mOnPrimary : AtmoColor.mPrimary
                }
                NText {
                    text: pluginApi?.tr("panel.pickAgain")
                    color: emptyPalBtn.containsMouse ? AtmoColor.mOnPrimary : AtmoColor.mPrimary
                    pointSize: Style.fontSizeS
                }
            }
            MouseArea {
                id: emptyPalBtn
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: mainInstance?.runPalette(pluginApi)
            }
        }
        Column {
            visible: root.paletteColors.length > 0
            width: parent.width
            spacing: Style.marginM
            Rectangle {
                width: parent.width
                height: 36
                radius: Style.radiusM
                color: pickAgainPalBtn.containsMouse ? AtmoColor.mPrimary : AtmoColor.mSurface
                border.color: AtmoColor.mPrimary
                border.width: Style.capsuleBorderWidth
                Row {
                    anchors.centerIn: parent
                    spacing: Style.marginS
                    AtmoIcon {
                        icon: "palette"
                        color: pickAgainPalBtn.containsMouse ? AtmoColor.mOnPrimary : AtmoColor.mPrimary
                    }
                    NText {
                        text: pluginApi?.tr("panel.pickAgain")
                        color: pickAgainPalBtn.containsMouse ? AtmoColor.mOnPrimary : AtmoColor.mPrimary
                        pointSize: Style.fontSizeS
                    }
                }
                MouseArea {
                    id: pickAgainPalBtn
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mainInstance?.runPalette(pluginApi)
                }
            }
            Flow {
                width: parent.width
                spacing: Style.marginS
                Repeater {
                    model: root.paletteColors
                    delegate: Rectangle {
                        id: paletteSwatch
                        required property var modelData
                        width: (root.width - Style.marginS * 2) / 3 - Style.marginS
                        height: width * 0.7
                        radius: Style.radiusM
                        color: paletteSwatch.modelData
                        border.color: swatchBtn.containsMouse ? AtmoColor.mPrimary : Style.capsuleBorderColor
                        border.width: swatchBtn.containsMouse ? 2 : Style.capsuleBorderWidth
                        NText {
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: Style.marginXS
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: paletteSwatch.modelData.toUpperCase()
                            pointSize: Style.fontSizeXS
                            color: "white"
                            style: Text.Outline
                            styleColor: "#00000066"
                        }
                        MouseArea {
                            id: swatchBtn
                            readonly property var presentationIdentity: paletteSwatch.modelData
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root._copy(paletteSwatch.modelData)
                                root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("panel.colorCopied", { color: paletteSwatch.modelData }) })
                            }
                            onEntered: root.pluginApi?.showTooltip?.(swatchBtn, paletteSwatch.modelData.toUpperCase() + " — " + pluginApi?.tr("panel.clickToCopy"))
                            onExited: root.pluginApi?.hideTooltip?.(swatchBtn)
                        }
                    }
                }
            }
            Rectangle {
                width: parent.width
                height: 36
                radius: Style.radiusM
                color: cssBtn.containsMouse ? AtmoColor.mSurfaceVariant : AtmoColor.mSurface
                border.color: Style.capsuleBorderColor
                border.width: Style.capsuleBorderWidth
                Row {
                    anchors.centerIn: parent
                    spacing: Style.marginS
                    AtmoIcon {
                        icon: "copy"
                        color: cssBtn.containsMouse ? AtmoColor.mOnSurface : AtmoColor.mOnSurfaceVariant
                    }
                    NText {
                        text: pluginApi?.tr("palette.cssVars")
                        color: cssBtn.containsMouse ? AtmoColor.mOnSurface : AtmoColor.mOnSurfaceVariant
                        pointSize: Style.fontSizeS
                    }
                }
                MouseArea {
                    id: cssBtn
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var css = root.paletteColors.map(function(c, i) {
                            return "--color-" + (i + 1) + ": " + c + ";"
                        }).join("\n")
                        root._copy(css)
                        root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("panel.cssVarsCopied") })
                    }
                }
            }
            Rectangle {
                width: parent.width
                height: 36
                radius: Style.radiusM
                color: hexBtn.containsMouse ? AtmoColor.mSurfaceVariant : AtmoColor.mSurface
                border.color: Style.capsuleBorderColor
                border.width: Style.capsuleBorderWidth
                Row {
                    anchors.centerIn: parent
                    spacing: Style.marginS
                    AtmoIcon {
                        icon: "list"
                        color: hexBtn.containsMouse ? AtmoColor.mOnSurface : AtmoColor.mOnSurfaceVariant
                    }
                    NText {
                        text: pluginApi?.tr("palette.hexList")
                        color: hexBtn.containsMouse ? AtmoColor.mOnSurface : AtmoColor.mOnSurfaceVariant
                        pointSize: Style.fontSizeS
                    }
                }
                MouseArea {
                    id: hexBtn
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root._copy(root.paletteColors.join("\n"))
                        root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("panel.hexListCopied") })
                    }
                }
            }
            Rectangle {
                width: parent.width
                height: 36
                radius: Style.radiusM
                color: palClr.containsMouse ? Qt.alpha(AtmoColor.mError, 0.15) : AtmoColor.mSurface
                border.color: palClr.containsMouse ? AtmoColor.mError : Style.capsuleBorderColor
                border.width: Style.capsuleBorderWidth
                Row {
                    anchors.centerIn: parent
                    spacing: Style.marginS
                    AtmoIcon {
                        icon: "trash"
                        color: palClr.containsMouse ? AtmoColor.mError : AtmoColor.mOnSurfaceVariant
                    }
                    NText {
                        text: pluginApi?.tr("panel.clearResult")
                        color: palClr.containsMouse ? AtmoColor.mError : AtmoColor.mOnSurfaceVariant
                        pointSize: Style.fontSizeS
                    }
                }
                MouseArea {
                    id: palClr
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.clear()
                    onEntered: root.pluginApi?.showTooltip?.(palClr, pluginApi?.tr("panel.clearResult"))
                    onExited: root.pluginApi?.hideTooltip?.(palClr)
                }
            }
        }
    }
}
