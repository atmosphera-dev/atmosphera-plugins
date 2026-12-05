import QtQuick
import Quickshell.Io
import qs.Widgets
import "../utils/utils.js" as U
import "../utils"
Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    property var    pluginApi:    null
    property var    mainInstance: null
    implicitWidth:  parent?.width ?? 0
    implicitHeight: contentCol.implicitHeight
    readonly property string ocrResult:       mainInstance?.ocrResult       ?? ""
    readonly property string ocrCapturePath:  mainInstance?.ocrCapturePath  ?? ""
    readonly property string translateResult: mainInstance?.translateResult  ?? ""
    readonly property bool   transAvailable:  mainInstance?.transAvailable  ?? false
    readonly property string ocrUrl: {
        var m = root.ocrResult.match(/https?:\/\/[^\s]+/)
        if (m) return m[0]
        var m2 = root.ocrResult.match(/www\.[a-zA-Z0-9\-]+\.[a-zA-Z]{2,}[^\s]*/)
        if (m2) return "https://" + m2[0]
        return ""
    }
    readonly property string ocrEmail: {
        var m = root.ocrResult.match(/[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}/)
        return m ? m[0] : ""
    }
    readonly property string ocrType: {
        if (root.ocrUrl   !== "") return "url"
        if (root.ocrEmail !== "") return "email"
        return "text"
    }
    property string selectedTransLang: "en"
    readonly property var transLangs: [
        { code: "en", name: "English"    }, { code: "ar", name: "Arabic"     },
        { code: "fr", name: "French"     }, { code: "es", name: "Spanish"    },
        { code: "de", name: "German"     }, { code: "it", name: "Italian"    },
        { code: "pt", name: "Portuguese" }, { code: "ru", name: "Russian"    },
        { code: "zh", name: "Chinese"    }, { code: "ja", name: "Japanese"   },
        { code: "ko", name: "Korean"     }, { code: "tr", name: "Turkish"    },
        { code: "hi", name: "Hindi"      }, { code: "nl", name: "Dutch"      },
        { code: "pl", name: "Polish"     }, { code: "sv", name: "Swedish"    },
        { code: "fa", name: "Persian"    }, { code: "id", name: "Indonesian" },
        { code: "uk", name: "Ukrainian"  }, { code: "vi", name: "Vietnamese" }
    ]
    readonly property var transLangModel: {
        var out = []
        for (var i = 0; i < transLangs.length; i++)
            out.push({ key: transLangs[i].code, name: transLangs[i].name })
        return out
    }
    // Reads from plugin settings — user can set a custom engine (DDG, Brave, etc.)
    // Falls back to Google if left empty.
    readonly property string searchEngineUrl: {
        var custom = pluginApi?.pluginSettings?.searchEngineUrl ?? ""
        return custom.trim() !== "" ? custom : "https://www.google.com/search?q="
    }
    ToolProcess { id: clipProc }
    function _copy(text) {
        if (!text || text === "") return
        clipProc.exec({ command: ["bash", "-c",
            "printf '%s' " + U.shellEscape(text) + " | wl-copy 2>/dev/null"] })
    }
    function _translate(text, lang) {
        if (mainInstance) mainInstance.runTranslate(text, lang)
    }
    function clear() {
        if (mainInstance) {
            mainInstance.clearOcrResult()
            mainInstance.activeTool = ""
        }
    }
    Column {
        id: contentCol
        width: parent.width
        spacing: root.theme.marginS
        Rectangle {
            width: parent.width; height: 160 * root.theme.uiScaleRatio
            radius: root.theme.radiusM; color: root.theme.mSurfaceVariant; clip: true
            visible: root.ocrCapturePath !== "" && root.ocrResult !== "" && ocrThumb.status === Image.Ready
            Image {
                id: ocrThumb; anchors.fill: parent
                source: (root.ocrCapturePath !== "" && root.ocrResult !== "")
                    ? ("file://" + root.ocrCapturePath) : ""
                fillMode: Image.PreserveAspectCrop; smooth: true; cache: false
            }
        }
        Rectangle {
            width: parent.width; height: 220 * root.theme.uiScaleRatio
            radius: root.theme.radiusM; color: root.theme.mSurface; clip: true
            border.color: root.theme.capsuleBorderColor
            border.width: root.theme.capsuleBorderWidth
            Flickable {
                id: ocrFlick; anchors.fill: parent; anchors.margins: root.theme.marginS
                contentHeight: ocrText.implicitHeight; clip: true
                interactive: ocrText.implicitHeight > ocrFlick.height
                TextEdit {
                    id: ocrText; width: ocrFlick.width; text: root.ocrResult
                    wrapMode: TextEdit.WordWrap; color: root.theme.mOnSurface
                    font.pointSize: root.theme.fontSizeS
                    horizontalAlignment: /[\u0600-\u06FF\u0590-\u05FF]/.test(root.ocrResult)
                        ? TextEdit.AlignRight : TextEdit.AlignLeft
                    selectByMouse: true; selectionColor: root.theme.mPrimary
                    selectedTextColor: root.theme.mOnPrimary
                    WheelHandler {
                        onWheel: event => { ocrFlick.flick(0, event.angleDelta.y * 5); event.accepted = false }
                    }
                }
            }
        }
        Row {
            width: parent.width; spacing: root.theme.marginXS
            Flow {
                width: parent.width - _ocrClearBtn.width - root.theme.marginS
                spacing: root.theme.marginXS
                Rectangle {
                    visible: root.ocrType === "url" || root.ocrType === "email"
                    height: 26; width: _ocrOpenRow.implicitWidth + root.theme.marginS * 2; radius: root.theme.radiusS
                    color: _ocrOpenMA.containsMouse ? root.theme.mPrimary : root.theme.mSurfaceVariant
                    Row {
                        id: _ocrOpenRow; anchors.centerIn: parent; spacing: root.theme.marginXS
                        AtmoIcon {
                            icon: root.ocrType === "email" ? "mail" : "external-link"
                            color: _ocrOpenMA.containsMouse ? root.theme.mOnPrimary : root.theme.mOnSurface; scale: 0.8
                        }
                        NText {
                            text: root.ocrType === "email"
                                ? pluginApi?.tr("panel.composeMail") : pluginApi?.tr("panel.openUrl")
                            color: _ocrOpenMA.containsMouse ? root.theme.mOnPrimary : root.theme.mOnSurface
                            pointSize: root.theme.fontSizeXS
                        }
                    }
                    MouseArea {
                        id: _ocrOpenMA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.ocrType === "email"
                            ? Qt.openUrlExternally("mailto:" + root.ocrEmail)
                            : Qt.openUrlExternally(root.ocrUrl)
                    }
                }
                Rectangle {
                    height: 26; width: _ocrSearchRow.implicitWidth + root.theme.marginS * 2; radius: root.theme.radiusS
                    color: _ocrSearchMA.containsMouse ? root.theme.mPrimary : root.theme.mSurfaceVariant
                    Row {
                        id: _ocrSearchRow; anchors.centerIn: parent; spacing: root.theme.marginXS
                        AtmoIcon { icon: "search"; color: _ocrSearchMA.containsMouse ? root.theme.mOnPrimary : root.theme.mOnSurface; scale: 0.8 }
                        NText { text: pluginApi?.tr("panel.searchText"); color: _ocrSearchMA.containsMouse ? root.theme.mOnPrimary : root.theme.mOnSurface; pointSize: root.theme.fontSizeXS }
                    }
                    MouseArea {
                        id: _ocrSearchMA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: Qt.openUrlExternally(root.searchEngineUrl + encodeURIComponent(root.ocrResult.trim()))
                    }
                }
                Rectangle {
                    height: 26; width: _ocrCopyRow.implicitWidth + root.theme.marginS * 2; radius: root.theme.radiusS
                    color: _ocrCopyMA.containsMouse ? root.theme.mPrimary : root.theme.mSurfaceVariant
                    Row {
                        id: _ocrCopyRow; anchors.centerIn: parent; spacing: root.theme.marginXS
                        AtmoIcon { icon: "copy"; color: _ocrCopyMA.containsMouse ? root.theme.mOnPrimary : root.theme.mOnSurface; scale: 0.8 }
                        NText { text: pluginApi?.tr("panel.copy"); color: _ocrCopyMA.containsMouse ? root.theme.mOnPrimary : root.theme.mOnSurface; pointSize: root.theme.fontSizeXS }
                    }
                    MouseArea {
                        id: _ocrCopyMA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { root._copy(root.ocrResult); root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("panel.copyText") }) }
                    }
                }
            }
            Rectangle {
                id: _ocrClearBtn; height: 26; width: _ocrClearRow.implicitWidth + root.theme.marginM * 2; radius: root.theme.radiusS
                color: _ocrClearMA.containsMouse
                    ? Qt.rgba(root.theme.mError.r, root.theme.mError.g, root.theme.mError.b, 0.15) : root.theme.mSurfaceVariant
                border.color: root.theme.mError; border.width: root.theme.capsuleBorderWidth
                Row {
                    id: _ocrClearRow; anchors.centerIn: parent; spacing: root.theme.marginXS
                    AtmoIcon { icon: "trash"; color: _ocrClearMA.containsMouse ? root.theme.mError : root.theme.mOnSurfaceVariant; scale: 0.8 }
                    NText { text: pluginApi?.tr("panel.clearResult"); color: _ocrClearMA.containsMouse ? root.theme.mError : root.theme.mOnSurfaceVariant; pointSize: root.theme.fontSizeXS }
                }
                MouseArea {
                    id: _ocrClearMA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.clear()
                    onEntered: root.pluginApi?.showTooltip?.(_ocrClearMA, pluginApi?.tr("panel.clearResult"))
                    onExited: root.pluginApi?.hideTooltip?.(_ocrClearMA)
                }
            }
        }
        Row {
            width: parent.width; spacing: root.theme.marginS
            Rectangle { width: 32; height: 1; color: root.theme.mOnSurfaceVariant; opacity: 0.25; anchors.verticalCenter: parent.verticalCenter }
            AtmoIcon { icon: "world"; color: root.theme.mOnSurfaceVariant; scale: 0.75 }
            NText { text: pluginApi?.tr("ocr.translateSection"); color: root.theme.mOnSurfaceVariant; pointSize: root.theme.fontSizeXS }
            Rectangle {
                height: 1; color: root.theme.mOnSurfaceVariant; opacity: 0.25
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 32 - root.theme.marginS * 3 - 16 - _transLabel.implicitWidth
            }
            NText { id: _transLabel; visible: false; text: pluginApi?.tr("ocr.translateSection") }
        }
        NText {
            visible: !root.transAvailable; width: parent.width
            text: pluginApi?.tr("ocr.noTranslateTool")
            color: root.theme.mOnSurfaceVariant; pointSize: root.theme.fontSizeXS; wrapMode: Text.WordWrap
        }
        Column {
            width: parent.width; spacing: root.theme.marginS
            visible: root.transAvailable
            Row {
                width: parent.width; spacing: root.theme.marginS
                NComboBox {
                    width: parent.width - translateBtn.width - root.theme.marginS
                    label: pluginApi?.tr("panel.translateTo")
                    model: root.transLangModel
                    currentKey: root.selectedTransLang
                    minimumWidth: 100; popupHeight: 220
                    onSelected: (key) => { root.selectedTransLang = key }
                }
                Rectangle {
                    id: translateBtn; height: 34; width: 34; radius: root.theme.radiusM
                    color: transBtnMa.containsMouse ? root.theme.mPrimary : root.theme.mSurfaceVariant
                    AtmoIcon { anchors.centerIn: parent; icon: "world"; color: transBtnMa.containsMouse ? root.theme.mOnPrimary : root.theme.mOnSurface }
                    MouseArea {
                        id: transBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root._translate(root.ocrResult, root.selectedTransLang)
                        onEntered: root.pluginApi?.showTooltip?.(transBtnMa, pluginApi?.tr("panel.translateLabel"))
                        onExited: root.pluginApi?.hideTooltip?.(transBtnMa)
                    }
                }
            }
            Rectangle {
                width: parent.width; height: 140 * root.theme.uiScaleRatio
                radius: root.theme.radiusM; color: root.theme.mSurface; clip: true
                border.color: root.theme.capsuleBorderColor
                border.width: root.theme.capsuleBorderWidth
                visible: root.translateResult !== ""
                Flickable {
                    id: trFlick; anchors.fill: parent; anchors.margins: root.theme.marginS
                    contentHeight: trText.implicitHeight; clip: true
                    interactive: trText.implicitHeight > trFlick.height
                    TextEdit {
                        id: trText; width: trFlick.width; text: root.translateResult
                        color: root.theme.mOnSurface; font.pointSize: root.theme.fontSizeS
                        wrapMode: TextEdit.WordWrap
                        horizontalAlignment: /[\u0600-\u06FF\u0590-\u05FF]/.test(root.translateResult)
                            ? TextEdit.AlignRight : TextEdit.AlignLeft
                        selectByMouse: true; selectionColor: root.theme.mPrimary
                        selectedTextColor: root.theme.mOnPrimary
                        WheelHandler {
                            onWheel: event => { trFlick.flick(0, event.angleDelta.y * 5); event.accepted = false }
                        }
                    }
                }
                AtmoIcon {
                    icon: "copy"; color: root.theme.mOnSurfaceVariant
                    anchors.right: parent.right; anchors.top: parent.top; anchors.margins: root.theme.marginS
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root._copy(root.translateResult)
                            root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("panel.translationCopied") })
                        }
                    }
                }
            }
        }
    }
}
