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
    readonly property string pickedHex: {
        var v = mainInstance?.resultHex ?? ""
        return (typeof v === "string" && v.length === 7 && v.charAt(0) === "#") ? v : ""
    }
    readonly property string pickedRgb: {
        var v = mainInstance?.resultRgb ?? ""
        return (typeof v === "string" && v !== "") ? v : ""
    }
    readonly property string pickedHsv: {
        var v = mainInstance?.resultHsv ?? ""
        return (typeof v === "string" && v !== "") ? v : ""
    }
    readonly property string pickedHsl: {
        var v = mainInstance?.resultHsl ?? ""
        return (typeof v === "string" && v !== "") ? v : ""
    }
    readonly property string colorCapturePath: mainInstance?.colorCapturePath ?? ""
    readonly property int    colorCacheBust:   mainInstance?.colorCacheBust ?? 0
    readonly property var    colorHistory:     mainInstance?.colorHistory ?? []
    ToolProcess { id: clipProc }
    function _copy(text) {
        if (!text || text === "") return
        clipProc.exec({
            command: ["bash", "-c", "printf '%s' " + U.shellEscape(text) + " | wl-copy 2>/dev/null"]
        })
    }
    function clear() {
        if (mainInstance) {
            mainInstance.clearColorResult()
            mainInstance.activeTool = ""
        }
    }
    Column {
        id: contentCol
        width: parent.width
        spacing: root.theme.marginM
        Rectangle {
            width: parent.width
            height: 36
            radius: root.theme.radiusM
            color: pickAgainBtn.containsMouse ? root.theme.mPrimary : root.theme.mSurface
            border.color: root.theme.mPrimary
            border.width: root.theme.capsuleBorderWidth
            Row {
                anchors.centerIn: parent
                spacing: root.theme.marginS
                AtmoIcon {
                    icon: "color-picker"
                    color: pickAgainBtn.containsMouse ? root.theme.mOnPrimary : root.theme.mPrimary
                }
                NText {
                    text: pluginApi?.tr("panel.pickAgain")
                    color: pickAgainBtn.containsMouse ? root.theme.mOnPrimary : root.theme.mPrimary
                    pointSize: root.theme.fontSizeS
                }
            }
            MouseArea {
                id: pickAgainBtn
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: mainInstance?.runColorPicker(pluginApi)
            }
        }
        Column {
            visible: root.pickedHex !== ""
            width: parent.width
            spacing: root.theme.marginM
            Row {
                width: parent.width
                spacing: root.theme.marginM
                Rectangle {
                    width: 110
                    height: 110
                    radius: root.theme.radiusM
                    color: root.theme.mSurfaceVariant
                    clip: true
                    border.color: root.theme.capsuleBorderColor
                    border.width: root.theme.capsuleBorderWidth
                    Image {
                        id: pixelImg
                        anchors.fill: parent
                        source: root.colorCapturePath !== ""
                            ? ("file://" + root.colorCapturePath + "?b=" + root.colorCacheBust)
                            : ""
                        fillMode: Image.Stretch
                        smooth: false
                        cache: false
                        visible: status === Image.Ready
                        onStatusChanged: {
                            if (status === Image.Ready) visible = true
                        }
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width:  12
                        height: 12
                        radius: 6
                        color: "transparent"
                        border.color: "white"
                        border.width: 2
                        visible: root.colorCapturePath !== ""
                        z:1
                    }
                    NText {
                        anchors.centerIn: parent
                        visible: pixelImg.status !== Image.Ready
                        text: pluginApi?.tr("panel.loading")
                        color: root.theme.mOnSurfaceVariant
                        pointSize: root.theme.fontSizeS
                    }
                }
                Column {
                    width: parent.width - 110 - root.theme.marginM
                    spacing: root.theme.marginS
                    Rectangle {
                        id: colorSwatch
                        width: parent.width
                        height: 72
                        radius: root.theme.radiusM
                        color: root.pickedHex !== "" ? root.pickedHex : "#888888"
                        border.color: root.theme.capsuleBorderColor
                        border.width: root.theme.capsuleBorderWidth
                        Behavior on color {
                            ColorAnimation { duration: 150 }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root._copy(root.pickedHex)
                                root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("panel.formatCopied", { label: pluginApi?.tr("panel.labelHex") }) })
                            }
                        }
                    }
                    NText {
                        width: parent.width
                        text: root.pickedHex.toUpperCase()
                        color: root.theme.mOnSurface
                        font.weight: Font.Bold
                        pointSize: root.theme.fontSizeM
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }
            Repeater {
                model: [
                    { label: pluginApi?.tr("panel.labelHex"), value: root.pickedHex },
                    { label: pluginApi?.tr("panel.labelRgb"), value: root.pickedRgb },
                    { label: pluginApi?.tr("panel.labelHsl"), value: root.pickedHsl },
                    { label: pluginApi?.tr("panel.labelHsv"), value: root.pickedHsv }
                ]
                delegate: Rectangle {
                  required property var modelData
                    width: root.width
                    height: 36
                    radius: root.theme.radiusM
                    color: rh.containsMouse ? root.theme.mHover : root.theme.mSurface
                    border.color: root.theme.capsuleBorderColor
                    border.width: root.theme.capsuleBorderWidth
                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: root.theme.marginS
                        anchors.rightMargin: root.theme.marginS
                        spacing: root.theme.marginS
                        NText {
                            text: modelData.label
                            color: root.theme.mPrimary
                            font.weight: Font.Bold
                            pointSize: root.theme.fontSizeS
                            width: 36
                            height: parent.height
                            verticalAlignment: Text.AlignVCenter
                        }
                        NText {
                            text: modelData.value || "—"
                            color: root.theme.mOnSurface
                            pointSize: root.theme.fontSizeS
                            width: root.width - 90
                            height: parent.height
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }
                    }
                    AtmoIcon {
                        icon: "copy"
                        color: rh.containsMouse ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
                        anchors.right: parent.right
                        anchors.rightMargin: root.theme.marginS
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    MouseArea {
                        id: rh
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root._copy(modelData.value)
                            root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("panel.formatCopied", { label: modelData.label }) })
                        }
                    }
                }
            }
            Column {
                width: parent.width
                spacing: root.theme.marginS
                Rectangle {
                    width: parent.width
                    height: 36
                    radius: root.theme.radiusM
                    color: cah.containsMouse ? root.theme.mSurfaceVariant : root.theme.mSurface
                    border.color: root.theme.capsuleBorderColor
                    border.width: root.theme.capsuleBorderWidth
                    Row {
                        anchors.centerIn: parent
                        spacing: root.theme.marginS
                        AtmoIcon {
                            icon: "copy"
                            color: cah.containsMouse ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
                        }
                        NText {
                            text: pluginApi?.tr("panel.copyAll")
                            color: cah.containsMouse ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
                            pointSize: root.theme.fontSizeS
                        }
                    }
                    MouseArea {
                        id: cah
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root._copy(root.pickedHex + "\n" + root.pickedRgb + "\n" + root.pickedHsl + "\n" + root.pickedHsv)
                            root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("panel.allFormatsCopied") })
                        }
                    }
                }
                Rectangle {
                    width: parent.width
                    height: 36
                    radius: root.theme.radiusM
                    color: clrh.containsMouse ? Qt.alpha(root.theme.mError, 0.15) : root.theme.mSurface
                    border.color: clrh.containsMouse ? root.theme.mError : root.theme.capsuleBorderColor
                    border.width: root.theme.capsuleBorderWidth
                    Row {
                        anchors.centerIn: parent
                        spacing: root.theme.marginS
                        AtmoIcon {
                            icon: "trash"
                            color: clrh.containsMouse ? root.theme.mError : root.theme.mOnSurfaceVariant
                        }
                        NText {
                            text: pluginApi?.tr("panel.clearResult")
                            color: clrh.containsMouse ? root.theme.mError : root.theme.mOnSurfaceVariant
                            pointSize: root.theme.fontSizeS
                        }
                    }
                    MouseArea {
                        id: clrh
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.clear()
                    }
                }
            }
        }
        Column {
            width: parent.width
            spacing: root.theme.marginS
            visible: root.colorHistory.length > 0

            Item {
                width:  parent.width
                height: 22

                Rectangle {
                    anchors.left:           parent.left
                    anchors.right:          historyLabel.left
                    anchors.rightMargin:    root.theme.marginS
                    anchors.verticalCenter: parent.verticalCenter
                    height:  1
                    color:   root.theme.mOnSurfaceVariant
                    opacity: 0.3
                }

                NText {
                    id:              historyLabel
                    anchors.centerIn: parent
                    text:             pluginApi?.tr("panel.history")
                    color:            root.theme.mOnSurfaceVariant
                    pointSize:        root.theme.fontSizeXS
                }

                Rectangle {
                    anchors.left:           historyLabel.right
                    anchors.leftMargin:     root.theme.marginS
                    anchors.right:          clearHistoryBtn.left
                    anchors.rightMargin:    root.theme.marginS
                    anchors.verticalCenter: parent.verticalCenter
                    height:  1
                    color:   root.theme.mOnSurfaceVariant
                    opacity: 0.3
                }

                Rectangle {
                    id:                     clearHistoryBtn
                    anchors.right:          parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width:  22; height: 22
                    radius: root.theme.radiusS
                    color:  hhc.containsMouse ? root.theme.mError : "transparent"
                    AtmoIcon {
                        anchors.centerIn: parent
                        icon:  "trash"
                        scale: 0.75
                        color: hhc.containsMouse ? root.theme.mError : root.theme.mOnSurfaceVariant
                    }
                    MouseArea {
                        id:          hhc
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape:  Qt.PointingHandCursor
                        onClicked: {
                            mainInstance?.clearColorHistory()
                            root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("panel.historyCleared") })
                        }
                    }
                }
            }
            Flow {
                width: parent.width
                spacing: root.theme.marginS
                Repeater {
                    model: root.colorHistory
                    delegate: Rectangle {
                        id: historySwatch
                        required property var modelData
                        width: 28
                        height: 28
                        radius: root.theme.radiusS
                        border.color: hh.containsMouse ? root.theme.mPrimary : root.theme.capsuleBorderColor
                        border.width: hh.containsMouse ? 2 : root.theme.capsuleBorderWidth
                        Component.onCompleted: color = historySwatch.modelData
                        MouseArea {
                            id: hh
                            readonly property var presentationIdentity: historySwatch.modelData
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root._copy(historySwatch.modelData)
                                root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("panel.colorCopied", { color: historySwatch.modelData }) })
                            }
                            onEntered: root.pluginApi?.showTooltip?.(hh, historySwatch.modelData.toUpperCase() + " — " + pluginApi?.tr("panel.clickToCopy"))
                            onExited: root.pluginApi?.hideTooltip?.(hh)
                        }
                    }
                }
            }
        }
    }
}
