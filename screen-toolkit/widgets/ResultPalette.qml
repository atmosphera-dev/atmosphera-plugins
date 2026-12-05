pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import qs.Widgets
import "../utils/utils.js" as U
import "../utils"
Item {
    readonly property var theme: pluginApi?.theme ?? null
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
        spacing: root.theme.marginM
        Rectangle {
            visible: root.paletteColors.length === 0
            width: parent.width
            height: 36
            radius: root.theme.radiusM
            color: emptyPalBtn.containsMouse ? root.theme.mPrimary : root.theme.mSurface
            border.color: root.theme.mPrimary
            border.width: root.theme.capsuleBorderWidth
            Row {
                anchors.centerIn: parent
                spacing: root.theme.marginS
                AtmoIcon {
                    icon: "palette"
                    color: emptyPalBtn.containsMouse ? root.theme.mOnPrimary : root.theme.mPrimary
                }
                NText {
                    text: pluginApi?.tr("panel.pickAgain")
                    color: emptyPalBtn.containsMouse ? root.theme.mOnPrimary : root.theme.mPrimary
                    pointSize: root.theme.fontSizeS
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
            spacing: root.theme.marginM
            Rectangle {
                width: parent.width
                height: 36
                radius: root.theme.radiusM
                color: pickAgainPalBtn.containsMouse ? root.theme.mPrimary : root.theme.mSurface
                border.color: root.theme.mPrimary
                border.width: root.theme.capsuleBorderWidth
                Row {
                    anchors.centerIn: parent
                    spacing: root.theme.marginS
                    AtmoIcon {
                        icon: "palette"
                        color: pickAgainPalBtn.containsMouse ? root.theme.mOnPrimary : root.theme.mPrimary
                    }
                    NText {
                        text: pluginApi?.tr("panel.pickAgain")
                        color: pickAgainPalBtn.containsMouse ? root.theme.mOnPrimary : root.theme.mPrimary
                        pointSize: root.theme.fontSizeS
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
                spacing: root.theme.marginS
                Repeater {
                    model: root.paletteColors
                    delegate: Rectangle {
                        id: paletteSwatch
                        required property var modelData
                        width: (root.width - root.theme.marginS * 2) / 3 - root.theme.marginS
                        height: width * 0.7
                        radius: root.theme.radiusM
                        color: paletteSwatch.modelData
                        border.color: swatchBtn.containsMouse ? root.theme.mPrimary : root.theme.capsuleBorderColor
                        border.width: swatchBtn.containsMouse ? 2 : root.theme.capsuleBorderWidth
                        NText {
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: root.theme.marginXS
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: paletteSwatch.modelData.toUpperCase()
                            pointSize: root.theme.fontSizeXS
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
                radius: root.theme.radiusM
                color: cssBtn.containsMouse ? root.theme.mSurfaceVariant : root.theme.mSurface
                border.color: root.theme.capsuleBorderColor
                border.width: root.theme.capsuleBorderWidth
                Row {
                    anchors.centerIn: parent
                    spacing: root.theme.marginS
                    AtmoIcon {
                        icon: "copy"
                        color: cssBtn.containsMouse ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
                    }
                    NText {
                        text: pluginApi?.tr("palette.cssVars")
                        color: cssBtn.containsMouse ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
                        pointSize: root.theme.fontSizeS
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
                radius: root.theme.radiusM
                color: hexBtn.containsMouse ? root.theme.mSurfaceVariant : root.theme.mSurface
                border.color: root.theme.capsuleBorderColor
                border.width: root.theme.capsuleBorderWidth
                Row {
                    anchors.centerIn: parent
                    spacing: root.theme.marginS
                    AtmoIcon {
                        icon: "list"
                        color: hexBtn.containsMouse ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
                    }
                    NText {
                        text: pluginApi?.tr("palette.hexList")
                        color: hexBtn.containsMouse ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
                        pointSize: root.theme.fontSizeS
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
                radius: root.theme.radiusM
                color: palClr.containsMouse ? Qt.alpha(root.theme.mError, 0.15) : root.theme.mSurface
                border.color: palClr.containsMouse ? root.theme.mError : root.theme.capsuleBorderColor
                border.width: root.theme.capsuleBorderWidth
                Row {
                    anchors.centerIn: parent
                    spacing: root.theme.marginS
                    AtmoIcon {
                        icon: "trash"
                        color: palClr.containsMouse ? root.theme.mError : root.theme.mOnSurfaceVariant
                    }
                    NText {
                        text: pluginApi?.tr("panel.clearResult")
                        color: palClr.containsMouse ? root.theme.mError : root.theme.mOnSurfaceVariant
                        pointSize: root.theme.fontSizeS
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
