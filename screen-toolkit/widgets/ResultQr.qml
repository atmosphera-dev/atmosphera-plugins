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
    readonly property string qrResult: mainInstance?.qrResult ?? ""
    readonly property string qrCapturePath: mainInstance?.qrCapturePath ?? ""
    readonly property string qrType: {
        var r = root.qrResult
        if (r.startsWith("http://") || r.startsWith("https://")) return "url"
        if (r.startsWith("WIFI:")) return "wifi"
        if (r.startsWith("BEGIN:VCARD")) return "contact"
        if (r.startsWith("mailto:")) return "email"
        if (r.startsWith("otpauth://")) return "otp"
        return "text"
    }
    readonly property string qrWifiName: {
        if (root.qrType !== "wifi") return ""
        var m = root.qrResult.match(/S:([^;]+)/)
        return m ? m[1] : ""
    }
    readonly property string qrWifiPass: {
        if (root.qrType !== "wifi") return ""
        var m = root.qrResult.match(/P:([^;]+)/)
        return m ? m[1] : ""
    }
    ToolProcess { id: clipProc }
    function _copy(text) {
        if (!text || text === "") return
        clipProc.exec({
            command: ["bash", "-c", "printf '%s' " + U.shellEscape(text) + " | wl-copy 2>/dev/null"]
        })
    }
    function clear() {
        if (mainInstance) {
            mainInstance.clearQrResult()
            mainInstance.activeTool = ""
        }
    }
    Column {
        id: contentCol
        width: parent.width
        spacing: root.theme.marginM
        Row {
            width: parent.width
            spacing: root.theme.marginS
            AtmoIcon {
                icon: "qrcode"
                color: root.theme.mPrimary
                anchors.verticalCenter: parent.verticalCenter
            }
            NText {
                text: pluginApi?.tr("tools.qr")
                color: root.theme.mPrimary
                font.weight: Font.Bold
                pointSize: root.theme.fontSizeS
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        Rectangle {
            width: parent.width
            height: Math.min(
                qrThumb.implicitHeight * (parent.width / Math.max(qrThumb.implicitWidth, 1)),
                160 * root.theme.uiScaleRatio
            )
            radius: root.theme.radiusM
            color: "transparent"
            clip: true
            border.color: root.theme.capsuleBorderColor
            border.width: root.theme.capsuleBorderWidth
            visible: root.qrCapturePath !== "" && root.qrResult !== "" && qrThumb.status === Image.Ready
            Image {
                id: qrThumb
                anchors.fill: parent
                source: (root.qrCapturePath !== "" && root.qrResult !== "")
                    ? ("file://" + root.qrCapturePath)
                    : ""
                fillMode: Image.PreserveAspectFit
                smooth: true
                cache: false
            }
        }
        Rectangle {
            height: 26
            width: qrBadge.implicitWidth + root.theme.marginM * 2
            radius: root.theme.radiusS
            color: Qt.alpha(root.theme.mPrimary, 0.15)
            NText {
                id: qrBadge
                anchors.centerIn: parent
                font.weight: Font.Bold
                pointSize: root.theme.fontSizeXS
                color: root.theme.mPrimary
                text: root.qrType === "url" ? "🔗 URL"
                    : root.qrType === "wifi" ? "📶 WiFi"
                    : root.qrType === "contact" ? "👤 Contact"
                    : root.qrType === "email" ? "✉️ Email"
                    : root.qrType === "otp" ? "🔐 OTP"
                    : "📄 Text"
            }
        }
        Column {
            width: parent.width
            spacing: root.theme.marginS
            visible: root.qrType === "wifi"
            Rectangle {
                width: parent.width
                height: 38
                radius: root.theme.radiusM
                color: root.theme.mSurface
                border.color: root.theme.capsuleBorderColor
                border.width: root.theme.capsuleBorderWidth
                Row {
                    anchors.fill: parent
                    anchors.margins: root.theme.marginS
                    spacing: root.theme.marginS
                    AtmoIcon {
                        icon: "wifi"
                        color: root.theme.mPrimary
                    }
                    NText {
                        text: root.qrWifiName || "Unknown"
                        color: root.theme.mOnSurface
                        font.weight: Font.Bold
                        pointSize: root.theme.fontSizeS
                    }
                }
            }
            Rectangle {
                width: parent.width
                height: 38
                radius: root.theme.radiusM
                color: wph.containsMouse ? root.theme.mHover : root.theme.mSurface
                border.color: root.theme.capsuleBorderColor
                border.width: root.theme.capsuleBorderWidth
                Row {
                    anchors.fill: parent
                    anchors.margins: root.theme.marginS
                    spacing: root.theme.marginS
                    AtmoIcon {
                        icon: "key"
                        color: root.theme.mOnSurfaceVariant
                    }
                    NText {
                        text: root.qrWifiPass ? "••••••••" : pluginApi?.tr("panel.noPassword")
                        color: root.theme.mOnSurfaceVariant
                        pointSize: root.theme.fontSizeS
                    }
                    AtmoIcon {
                        icon: "copy"
                        color: root.theme.mOnSurfaceVariant
                    }
                }
                MouseArea {
                    id: wph
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    enabled: root.qrWifiPass !== ""
                    onClicked: {
                        root._copy(root.qrWifiPass)
                        root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("panel.passwordCopied") })
                    }
                }
            }
        }
        Rectangle {
            width: parent.width
            height: 120 * root.theme.uiScaleRatio
            radius: root.theme.radiusM
            color: root.theme.mSurface
            clip: true
            border.color: root.theme.capsuleBorderColor
            border.width: root.theme.capsuleBorderWidth
            visible: root.qrType !== "wifi"
            Flickable {
                id: qrFlick
                anchors.fill: parent
                anchors.margins: root.theme.marginS
                contentHeight: qrText.implicitHeight
                clip: true
                interactive: qrText.implicitHeight > qrFlick.height
                TextEdit {
                    id: qrText
                    width: qrFlick.width
                    text: root.qrResult
                    wrapMode: TextEdit.WordWrap
                    color: root.theme.mOnSurface
                    font.pointSize: root.theme.fontSizeS
                    selectByMouse: true
                    selectionColor: root.theme.mPrimary
                    selectedTextColor: root.theme.mOnPrimary
                    WheelHandler {
                        onWheel: event => {
                            qrFlick.flick(0, event.angleDelta.y * 5)
                            event.accepted = false
                        }
                    }
                }
            }
        }
        Row {
            width: parent.width
            spacing: root.theme.marginS
            Rectangle {
                width: parent.width - 46
                height: 38
                radius: root.theme.radiusM
                color: qah.containsMouse ? root.theme.mPrimary : root.theme.mSurface
                border.color: root.theme.mPrimary
                border.width: root.theme.capsuleBorderWidth
                Row {
                    anchors.centerIn: parent
                    spacing: root.theme.marginS
                    AtmoIcon {
                        icon: root.qrType === "url" ? "external-link"
                            : root.qrType === "email" ? "mail"
                            : "copy"
                        color: qah.containsMouse ? root.theme.mOnPrimary : root.theme.mPrimary
                    }
                    NText {
                        text: root.qrType === "url" ? pluginApi?.tr("panel.openUrl")
                            : root.qrType === "email" ? pluginApi?.tr("panel.composeEmail")
                            : pluginApi?.tr("panel.copy")
                        color: qah.containsMouse ? root.theme.mOnPrimary : root.theme.mPrimary
                        font.weight: Font.Bold
                        pointSize: root.theme.fontSizeS
                    }
                }
                MouseArea {
                    id: qah
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.qrType === "url" || root.qrType === "email") {
                            Qt.openUrlExternally(root.qrResult)
                        } else {
                            root._copy(root.qrResult)
                            root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("panel.copied") })
                        }
                    }
                }
            }
            Rectangle {
                width: 38
                height: 38
                radius: root.theme.radiusM
                color: qch.containsMouse ? Qt.alpha(root.theme.mError, 0.15) : root.theme.mSurface
                border.color: qch.containsMouse ? root.theme.mError : root.theme.capsuleBorderColor
                border.width: root.theme.capsuleBorderWidth
                AtmoIcon {
                    anchors.centerIn: parent
                    icon: "trash"
                    color: qch.containsMouse ? (root.theme.mError || "#f44336") : root.theme.mOnSurfaceVariant
                }
                MouseArea {
                    id: qch
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.clear()
                }
            }
        }
    }
}
