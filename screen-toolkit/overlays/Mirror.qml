pragma ComponentBehavior: Bound

import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Widgets
import "../utils/Feedback.js" as Feedback
import "../utils/utils.js" as U
import "../utils"
Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    property var  pluginApi: null
    property var actionPolicy: null
    property var _pendingShot: null
    property var _recordPolicy: null
    property var _recordFeedback: null
    property Item _cameraFeedbackItem: null
    property int _viewGeneration: 0
    property bool isVisible: false
    function show(screen, policy) {
        if (!policy?.context.current()) return false
        actionPolicy = policy
        if (screen) {
            var changed = screen !== _primaryScreen
            _primaryScreen = screen
            if (changed) { xPos = -1; yPos = -1 }
        } else if (_primaryScreen === null) {
            _primaryScreen = Quickshell.screens[0] ?? null
        }
        isVisible     = true
        _cameraActive = true
    }
    function hide() {
        ++_viewGeneration
        isVisible      = false
        _pendingShot   = null
        _cameraActive  = false
        _primaryScreen = null
        _cancelCountdown()
        if (_isRecording) _doStopRecord()
        pluginApi?.withCurrentScreen(screen => pluginApi?.closePanel(screen))
    }
    function toggle(screen, policy) {
        if (!isVisible) show(screen, policy)
        else            hide()
    }
    property bool   isSquare:      true
    property bool   isFlipped:     true
    property int    cameraIndex:   0
    property int    currentWidth:  300
    property int    currentHeight: 300
    property int    xPos: -1
    property int    yPos: -1
    property string scriptsDir:    ""
    property var    _primaryScreen:   null
    property bool   _cameraActive:    false
    property bool   _audioEnabled:    false
    property bool   _pinOnShot:       true
    property int    _countdown:        0
    property bool   _countdownActive:  false
    property string _pendingAction:    ""
    property bool   _isRecording:     false
    property bool   _isSaving:        false
    property int    _recElapsed:      0
    property string _recTmpPath:      ""
    readonly property int _ctrlBtnSize: root.theme.baseWidgetSize - root.theme.borderS
    readonly property int _ctrlPillH:   _ctrlBtnSize + root.theme.marginS * 2
    property var _imgCapture: null
    property var _recorder:   null
    function _formatTime(secs) {
        var m = Math.floor(secs / 60), s = secs % 60
        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
    }
    function _startCountdown(action) {
        if (_countdownActive || _isRecording) return
        _pendingAction   = action
        _countdown       = 3
        _countdownActive = true
        countdownTimer.start()
    }
    function _cancelCountdown() {
        countdownTimer.stop()
        _countdownActive = false
        _countdown       = 0
        _pendingAction   = ""
    }
    function _fireAction() {
        _countdownActive = false
        _countdown       = 0
        if      (_pendingAction === "screenshot") _doScreenshot()
        else if (_pendingAction === "record")     _doStartRecord()
        _pendingAction = ""
    }
    Timer {
        id: countdownTimer
        interval: 1000; repeat: true
        onTriggered: {
            root._countdown--
            if (root._countdown <= 0) { stop(); root._fireAction() }
        }
    }
    function _doScreenshot() {
        const camera = _imgCapture
        if (!camera || _pendingShot || screenshotProc.running || !actionPolicy?.context.current()) return
        _pendingShot = {camera: camera, policy: actionPolicy, view: _captureFeedbackView()}
        const id = camera.captureToFile(TempPaths.path("mirror-shot-" + Date.now() + ".png"))
        if (id < 0) _onImageCaptureError(camera)
    }
    function _takePendingShot(camera) {
        const shot = _pendingShot
        if (!shot || shot.camera !== camera) return null
        _pendingShot = null
        return shot
    }
    function _captureFeedbackView() {
        return { item: _cameraFeedbackItem, generation: _viewGeneration, policy: actionPolicy }
    }
    function _showCompletion(view, options) {
        return Feedback.showViewCompletion(pluginApi, view, isVisible, _viewGeneration,
            _cameraFeedbackItem, actionPolicy, options)
    }
    function _onImageCaptureError(camera) {
        const shot = _takePendingShot(camera)
        if (shot?.policy?.context.current())
            _showCompletion(shot.view, { kind: "error", title: pluginApi?.tr("mirror.screenshotFailed") })
    }
    function _onImageCaptured(camera, tmpPath) {
        const shot = _takePendingShot(camera)
        const policy = shot?.policy
        if (!policy?.context.current()) return false
        var home    = Quickshell.env("HOME")
        var dir     = U.screenshotDir(home, policy.settings.screenshotPath)
        var file    = U.buildFilename("mirror", ".png", policy.settings.filenameFormat)
        var filters = []
        if (root.isFlipped) filters.push("hflip")
        if (root.isSquare)  filters.push("crop=min(iw\\,ih):min(iw\\,ih)")
        screenshotProc.actionPolicy = policy
        screenshotProc.feedbackView = shot.view
        screenshotProc.destPath = dir + "/" + file
        screenshotProc.exec({ command: [
            "bash", scriptsDir + "mirror-screenshot.sh",
            tmpPath, dir, file, filters.join(",")
        ]})
    }
    ToolProcess {
        id: screenshotProc
        property var actionPolicy: null
        property var feedbackView: null
        property string destPath: ""
        onExited: (code) => {
            if (!actionPolicy?.context.current()) return
            if (code === 0) {
                if (root._pinOnShot) {
                    var mi = root.pluginApi?.mainInstance
                    if (mi && typeof mi.pinFile === "function")
                        mi.pinFile(destPath, root._primaryScreen)
                }
                root._showCompletion(feedbackView, {
                    kind: "notice", title: root.pluginApi?.tr("mirror.screenshotSaved"),
                    description: destPath, icon: "camera"
                })
            } else {
                root._showCompletion(feedbackView, { kind: "error", title: root.pluginApi?.tr("mirror.screenshotFailed") })
            }
        }
    }
    function _doStartRecord() {
        if (!root._recorder || root._isSaving || recSaveProc.running || !actionPolicy?.context.current()) return
        root._recordPolicy = actionPolicy
        root._recordFeedback = { recorder: root._recorder, view: _captureFeedbackView() }
        var tmpPath = TempPaths.path("mirror-record-" + Date.now() + ".mp4")
        root._recTmpPath  = tmpPath
        root._recorder.outputLocation = "file://" + tmpPath
        root._isRecording = true
        root._isSaving    = false
        root._recElapsed  = 0
        elapsedRecTimer.start()
        root._recorder.record()
    }
    function _doStopRecord() {
        if (!root._isRecording) return
        root._isRecording = false
        root._isSaving    = true
        elapsedRecTimer.stop()
        if (root._recorder) root._recorder.stop()
    }
    function _doSaveRecord() {
        const policy = root._recordPolicy
        if (!policy?.context.current()) { root._isSaving = false; return false }
        var home    = Quickshell.env("HOME")
        var dir     = U.videoDir(home, policy.settings.videoPath)
        var file    = U.buildFilename("mirror", ".mp4", policy.settings.filenameFormat)
        var filters = []
        if (root.isFlipped) filters.push("hflip")
        if (root.isSquare)  filters.push("crop=min(iw\\,ih):min(iw\\,ih)")
        recSaveProc.savedPath = dir + "/" + file
        recSaveProc.feedbackView = root._recordFeedback?.view
        recSaveProc.exec({ command: [
            "bash", scriptsDir + "mirror-record.sh",
            root._recTmpPath, dir, file, filters.join(","),
            root._audioEnabled ? "1" : "0"
        ]})
    }
    ToolProcess {
        id: recSaveProc
        property string savedPath: ""
        property var feedbackView: null
        onExited: (code) => {
            root._isSaving   = false
            root._recElapsed = 0
            root._recTmpPath = ""
            if (!root._recordPolicy?.context.current()) return
            if (code === 0)
                root._showCompletion(feedbackView, {
                    kind: "notice", title: root.pluginApi?.tr("mirror.recordSaved"),
                    description: recSaveProc.savedPath, icon: "device-floppy"
                })
            else
                root._showCompletion(feedbackView, { kind: "error", title: root.pluginApi?.tr("mirror.recordFailed") })
        }
    }
    Timer {
        id: elapsedRecTimer
        interval: 1000; repeat: true
        onTriggered: root._recElapsed++
    }
    Variants {
        model: Quickshell.screens
        delegate: PanelWindow {
            id: win
            required property ShellScreen modelData
            readonly property bool isPrimary: modelData === root._primaryScreen
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            visible: root.isVisible
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "noctalia-mirror"
            onVisibleChanged: {
                if (visible && isPrimary && root.xPos !== -1 && screen.width > 0) {
                    root.xPos = Math.max(0, Math.min(root.xPos, screen.width  - root.currentWidth))
                    root.yPos = Math.max(0, Math.min(root.yPos, screen.height - root.currentHeight))
                } else if (visible && isPrimary && root.xPos === -1 && screen.width > 0) {
                    root.xPos = screen.width  - root.currentWidth  - 24
                    root.yPos = Math.round((screen.height - root.currentHeight) / 2)
                }
            }
            readonly property bool isInteracting:
                isPrimary && (dragArea.pressed || resizeBR.pressed || resizeBL.pressed ||
                              resizeTR.pressed || resizeTL.pressed)
            Item { id: fullMask; anchors.fill: parent }
            mask: Region { item: !win.isPrimary ? null : (win.isInteracting ? fullMask : container) }
            MediaDevices { id: mediaDevices }
            Rectangle {
                id: container
                visible: win.isPrimary
                x: root.xPos;              y: root.yPos
                width:  root.currentWidth; height: root.currentHeight
                radius: root.theme.radiusL;     color: "black"; clip: true
                Loader {
                    id: cameraLoader
                    active: root._cameraActive && win.isPrimary
                    anchors.fill: parent
                    sourceComponent: Component {
                        Item {
                            anchors.fill: parent
                            Component.onCompleted: {
                                root._cameraFeedbackItem = fullMask
                                root._imgCapture = imgCap
                                root._recorder   = mediaRec
                            }
                            Component.onDestruction: {
                                root._takePendingShot(imgCap)
                                if (root._imgCapture === imgCap) {
                                    root._imgCapture = null
                                    root._cameraFeedbackItem = null
                                }
                                if (root._recorder   === mediaRec) root._recorder   = null
                            }
                            CaptureSession {
                                id: session
                                camera: Camera {
                                    active: true
                                    cameraDevice: {
                                        var inputs = mediaDevices.videoInputs
                                        if (inputs.length === 0) return mediaDevices.defaultVideoInput
                                        return inputs[root.cameraIndex % Math.max(1, inputs.length)]
                                    }
                                }
                                audioInput: root._audioEnabled ? micIn : null
                                videoOutput: videoOut
                                imageCapture: ImageCapture {
                                    id: imgCap
                                    onImageSaved:    (id, path) => root._onImageCaptured(imgCap, path)
                                    onErrorOccurred: (id, err, msg) => root._onImageCaptureError(imgCap)
                                }
                                recorder: MediaRecorder {
                                    id: mediaRec
                                    mediaFormat {
                                        fileFormat: MediaFormat.MPEG4
                                        videoCodec: MediaFormat.VideoCodec.H264
                                        audioCodec: MediaFormat.AudioCodec.AAC
                                    }
                                    videoBitRate: 8000000
                                    audioBitRate: 192000
                                    onRecorderStateChanged: {
                                        if (recorderState === MediaRecorder.StoppedState && root._isSaving)
                                            root._doSaveRecord()
                                    }
                                    onErrorOccurred: (error, errorString) => {
                                        root._isRecording = false
                                        root._isSaving    = false
                                        elapsedRecTimer.stop()
                                        root._recTmpPath  = ""
                                        root._recElapsed  = 0
                                        const activeRecord = root._recordFeedback
                                        const view = activeRecord?.recorder === mediaRec
                                            ? activeRecord.view : (root._recorder === mediaRec ? root._captureFeedbackView() : null)
                                        root._showCompletion(view, { kind: "error", title: root.pluginApi?.tr("mirror.recordFailed") })
                                    }
                                }
                            }
                            AudioInput { id: micIn }
                            VideoOutput {
                                id: videoOut
                                anchors.fill: parent
                                fillMode: VideoOutput.PreserveAspectCrop
                                transform: Scale {
                                    origin.x: videoOut.width / 2
                                    xScale: root.isFlipped ? -1 : 1
                                }
                            }
                        }
                    }
                }
                Column {
                    anchors.centerIn: parent; spacing: root.theme.marginS
                    visible: mediaDevices.videoInputs.length === 0
                    AtmoIcon { anchors.horizontalCenter: parent.horizontalCenter; icon: "video-off"; color: "white" }
                    NText { anchors.horizontalCenter: parent.horizontalCenter
                            text: root.pluginApi?.tr("mirror.noCamera"); color: "white"; pointSize: root.theme.fontSizeXS }
                }
                Rectangle {
                    anchors.fill: parent; radius: root.theme.radiusL
                    color: "transparent"; border.color: "#FF4444"; border.width: root.theme.borderL
                    visible: root._isRecording
                    SequentialAnimation on opacity {
                        running: root._isRecording; loops: Animation.Infinite
                        NumberAnimation { to: 0.3; duration: 600 }
                        NumberAnimation { to: 1.0; duration: 600 }
                    }
                }
                Rectangle {
                    visible: root._isRecording
                    anchors { top: parent.top; left: parent.left; margins: root.theme.marginXS * 2 }
                    width: recBadge.implicitWidth + root.theme.marginM; height: root.theme.marginXL + root.theme.marginXXS; radius: root.theme.radiusS
                    color: Qt.rgba(0, 0, 0, 0.65); z: 5
                    Row {
                        id: recBadge
                        anchors.centerIn: parent; spacing: root.theme.marginXS
                        Rectangle {
                            width: root.theme.marginXS * 2; height: root.theme.marginXS * 2; radius: root.theme.radiusXXS; color: "#FF4444"
                            anchors.verticalCenter: parent.verticalCenter
                            SequentialAnimation on opacity {
                                running: root._isRecording; loops: Animation.Infinite
                                NumberAnimation { to: 0.15; duration: 600 }
                                NumberAnimation { to: 1.0;  duration: 600 }
                            }
                        }
                        NText {
                            text: root.pluginApi?.tr("mirror.recordingInProgress", { time: root._formatTime(root._recElapsed) })
                            color: "white"; font.weight: Font.Bold; pointSize: root.theme.fontSizeXS
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
                Rectangle {
                    visible: root._isSaving
                    anchors { top: parent.top; left: parent.left; margins: root.theme.marginXS * 2 }
                    width: savingBadge.implicitWidth + root.theme.marginM; height: root.theme.marginXL + root.theme.marginXXS; radius: root.theme.radiusS
                    color: Qt.rgba(0, 0, 0, 0.65); z: 5
                    Row {
                        id: savingBadge
                        anchors.centerIn: parent; spacing: root.theme.marginXS
                        AtmoIcon {
                            icon: "device-floppy"; color: "white"
                            anchors.verticalCenter: parent.verticalCenter
                            SequentialAnimation on opacity {
                                running: root._isSaving; loops: Animation.Infinite
                                NumberAnimation { to: 0.3; duration: 500 }
                                NumberAnimation { to: 1.0; duration: 500 }
                            }
                        }
                        NText {
                            text: root.pluginApi?.tr("mirror.saving")
                            color: "white"; pointSize: root.theme.fontSizeXS
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
                Rectangle {
                    anchors.fill: parent; radius: root.theme.radiusL
                    color: Qt.rgba(0, 0, 0, 0.55); visible: root._countdownActive; z: 10
                    NText {
                        anchors.centerIn: parent
                        text: root._countdown > 0 ? root._countdown.toString() : ""
                        color: "white"
                        font.pixelSize: Math.min(container.width, container.height) * 0.45
                        font.weight: Font.Bold; style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, 0.6)
                        SequentialAnimation on scale {
                            running: root._countdownActive; loops: Animation.Infinite
                            NumberAnimation { from: 1.2; to: 0.85; duration: 900; easing.type: Easing.InQuad }
                            NumberAnimation { from: 0.85; to: 1.2;  duration: 100 }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: root._cancelCountdown()
                    }
                }
                HoverHandler { id: containerHover }
                MouseArea {
                    id: dragArea
                    anchors.fill: parent; hoverEnabled: true
                    enabled: !root._isRecording
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property point startPoint: Qt.point(0, 0)
                    property int startX: 0; property int startY: 0
                    onPressed: mouse => {
                        startPoint = mapToItem(null, mouse.x, mouse.y)
                        startX = root.xPos; startY = root.yPos
                    }
                    onPositionChanged: mouse => {
                        if (!pressed) return
                        var p = mapToItem(null, mouse.x, mouse.y)
                        root.xPos = Math.max(0, Math.min(win.screen.width  - root.currentWidth,  startX + (p.x - startPoint.x)))
                        root.yPos = Math.max(0, Math.min(win.screen.height - root.currentHeight, startY + (p.y - startPoint.y)))
                    }
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottomMargin: root.theme.marginM
                    width:  ctrlRow.implicitWidth + root.theme.marginM * 2
                    height: root._ctrlPillH; radius: root._ctrlPillH / 2
                    color:  Qt.rgba(0, 0, 0, 0.55); z: 3
                    opacity: (containerHover.hovered && !root._countdownActive && !root._isSaving) ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    Row {
                        id: ctrlRow
                        anchors.centerIn: parent; spacing: root.theme.marginS
                        Rectangle {
                            width: root._ctrlBtnSize; height: root._ctrlBtnSize; radius: root._ctrlBtnSize / 2
                            visible: !root._isRecording
                            color: sqHover.containsMouse ? Qt.rgba(1,1,1,0.2) : "transparent"
                            AtmoIcon { anchors.centerIn: parent; icon: root.isSquare ? "arrows-maximize" : "crop"; color: "white" }
                            MouseArea {
                                id: sqHover
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                                onClicked: {
                                    root.isSquare = !root.isSquare
                                    root.currentHeight = root.isSquare
                                        ? root.currentWidth
                                        : Math.max(100, Math.round(root.currentWidth * 9 / 16))
                                    root.xPos = Math.max(0, Math.min(win.screen.width  - root.currentWidth,  root.xPos))
                                    root.yPos = Math.max(0, Math.min(win.screen.height - root.currentHeight, root.yPos))
                                }
                                 onEntered: root.pluginApi?.showTooltip?.(parent, root.isSquare
                                    ? root.pluginApi?.tr("tooltips.switchToWide")
                                    : root.pluginApi?.tr("tooltips.switchToSquare"))
                                 onExited: root.pluginApi?.hideTooltip?.(parent)
                            }
                        }
                        Rectangle {
                            width: root._ctrlBtnSize; height: root._ctrlBtnSize; radius: root._ctrlBtnSize / 2
                            visible: !root._isRecording
                            color: root.isFlipped ? Qt.rgba(1,1,1,0.25) : (flipHover.containsMouse ? Qt.rgba(1,1,1,0.15) : "transparent")
                            AtmoIcon { anchors.centerIn: parent; icon: "flip-horizontal"; color: "white" }
                            MouseArea {
                                id: flipHover
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                                onClicked: root.isFlipped = !root.isFlipped
                                 onEntered: root.pluginApi?.showTooltip?.(parent, root.isFlipped
                                    ? root.pluginApi?.tr("tooltips.unflipCamera")
                                    : root.pluginApi?.tr("tooltips.flipCamera"))
                                 onExited: root.pluginApi?.hideTooltip?.(parent)
                            }
                        }
                        Rectangle {
                            width: root._ctrlBtnSize; height: root._ctrlBtnSize; radius: root._ctrlBtnSize / 2
                            color: shotHover.containsMouse ? Qt.rgba(1,1,1,0.25) : "transparent"
                            AtmoIcon { anchors.centerIn: parent; icon: "camera"; color: "white" }
                            MouseArea {
                                id: shotHover
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                                onClicked: {
                                    if (root._isRecording) root._doScreenshot()
                                    else root._startCountdown("screenshot")
                                }
                                 onEntered: root.pluginApi?.showTooltip?.(parent, root.pluginApi?.tr("mirror.takeScreenshot"))
                                 onExited:  root.pluginApi?.hideTooltip?.(parent)
                            }
                        }
                        Rectangle {
                            width: root._ctrlBtnSize; height: root._ctrlBtnSize; radius: root._ctrlBtnSize / 2
                            color: recHover.containsMouse
                                ? (root._isRecording ? Qt.rgba(1,0,0,0.55) : Qt.rgba(1,1,1,0.25))
                                : (root._isRecording ? Qt.rgba(1,0,0,0.30) : "transparent")
                            Behavior on color { ColorAnimation { duration: 120 } }
                            AtmoIcon {
                                anchors.centerIn: parent
                                icon:  root._isRecording ? "square" : "video"
                                color: root._isRecording ? "#FF4444" : "white"
                            }
                            MouseArea {
                                id: recHover
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                                onClicked: {
                                    if (root._isRecording) root._doStopRecord()
                                    else root._startCountdown("record")
                                }
                                 onEntered: root.pluginApi?.showTooltip?.(parent, root._isRecording
                                    ? root.pluginApi?.tr("mirror.stopRecord")
                                    : root.pluginApi?.tr("mirror.startRecord"))
                                 onExited: root.pluginApi?.hideTooltip?.(parent)
                            }
                        }
                        Rectangle {
                            width: root._ctrlBtnSize; height: root._ctrlBtnSize; radius: root._ctrlBtnSize / 2
                            color: root._audioEnabled
                                ? Qt.rgba(1,1,1,0.25)
                                : (micHover.containsMouse ? Qt.rgba(1,1,1,0.15) : "transparent")
                            opacity: root._isRecording ? 0.4 : 1.0
                            Behavior on opacity { NumberAnimation { duration: 120 } }
                            AtmoIcon {
                                anchors.centerIn: parent
                                icon:  root._audioEnabled ? "microphone" : "microphone-off"
                                color: root._audioEnabled ? "white" : Qt.rgba(1,1,1,0.45)
                            }
                            MouseArea {
                                id: micHover
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                                enabled: !root._isRecording
                                onClicked: root._audioEnabled = !root._audioEnabled
                                 onEntered: root.pluginApi?.showTooltip?.(parent, root._audioEnabled
                                    ? root.pluginApi?.tr("mirror.micDisable")
                                    : root.pluginApi?.tr("mirror.micEnable"))
                                 onExited: root.pluginApi?.hideTooltip?.(parent)
                            }
                        }
                        Rectangle {
                            width: root._ctrlBtnSize; height: root._ctrlBtnSize; radius: root._ctrlBtnSize / 2
                            visible: !root._isRecording
                            color: root._pinOnShot ? Qt.rgba(1,1,1,0.25) : (pinToggleMA.containsMouse ? Qt.rgba(1,1,1,0.15) : "transparent")
                            AtmoIcon { anchors.centerIn: parent; icon: root._pinOnShot ? "pin" : "pinned-off"; color: "white" }
                            MouseArea {
                                id: pinToggleMA
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                                onClicked: root._pinOnShot = !root._pinOnShot
                                 onEntered: root.pluginApi?.showTooltip?.(parent, root._pinOnShot
                                    ? root.pluginApi?.tr("mirror.pinDisable")
                                    : root.pluginApi?.tr("mirror.pinEnable"))
                                 onExited: root.pluginApi?.hideTooltip?.(parent)
                            }
                        }
                        Rectangle {
                            width: root._ctrlBtnSize; height: root._ctrlBtnSize; radius: root._ctrlBtnSize / 2
                            visible: mediaDevices.videoInputs.length > 1 && !root._isRecording
                            color: camHover.containsMouse ? Qt.rgba(1,1,1,0.2) : "transparent"
                            AtmoIcon { anchors.centerIn: parent; icon: "camera-rotate"; color: "white" }
                            MouseArea {
                                id: camHover
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                                onClicked: root.cameraIndex = (root.cameraIndex + 1) % mediaDevices.videoInputs.length
                                 onEntered: root.pluginApi?.showTooltip?.(parent, root.pluginApi?.tr("tooltips.switchCamera"))
                                 onExited:  root.pluginApi?.hideTooltip?.(parent)
                            }
                        }
                        Rectangle {
                            width: root._ctrlBtnSize; height: root._ctrlBtnSize; radius: root._ctrlBtnSize / 2
                            visible: !root._isRecording
                            color: closeHover.containsMouse ? Qt.rgba(1,1,1,0.2) : "transparent"
                            AtmoIcon { anchors.centerIn: parent; icon: "x"; color: "white" }
                            MouseArea {
                                id: closeHover
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.hide()
                                 onEntered: root.pluginApi?.showTooltip?.(parent, root.pluginApi?.tr("mirror.close"))
                                 onExited:  root.pluginApi?.hideTooltip?.(parent)
                            }
                        }
                    }
                }
                component ResizeHandle: MouseArea {
                    id: themeResizeHandle
                    property var theme
                    property int mode: 0
                    width: 24; height: 24; hoverEnabled: true; preventStealing: true
                    enabled: !root._isRecording
                    cursorShape: (mode === 0 || mode === 3) ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
                    z: 4
                    property point startPt: Qt.point(0, 0)
                    property int startW: 0; property int startH: 0
                    property int startX: 0; property int startY: 0
                    onPressed: mouse => {
                        startPt = mapToItem(null, mouse.x, mouse.y)
                        startW  = root.currentWidth;  startH = root.currentHeight
                        startX  = root.xPos;          startY = root.yPos
                        mouse.accepted = true
                    }
                    onPositionChanged: mouse => {
                        if (!pressed) return
                        var p  = mapToItem(null, mouse.x, mouse.y)
                        var dx = p.x - startPt.x
                        var nw = startW, nx = startX, ny = startY
                        if (mode === 0 || mode === 2) nw = Math.max(150, startW + dx)
                        else { nw = Math.max(150, startW - dx); nx = startX + (startW - nw) }
                        var nh = root.isSquare ? nw : Math.round(nw * 9 / 16)
                        nh = Math.max(100, nh)
                        if (mode === 2 || mode === 3) ny = startY + (startH - nh)
                        root.currentWidth  = nw; root.currentHeight = nh
                        root.xPos = Math.max(0, nx); root.yPos = Math.max(0, ny)
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: themeResizeHandle.theme.marginXS * 2; height: themeResizeHandle.theme.marginXS * 2; radius: themeResizeHandle.theme.radiusXXS
                        color: themeResizeHandle.theme.mPrimary
                        opacity: parent.containsMouse || parent.pressed ? 1.0 : 0.4
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                    }
                }
                ResizeHandle {
                  theme: root.theme
                  id: resizeBR; mode: 0; anchors.bottom: parent.bottom; anchors.right: parent.right; anchors.bottomMargin: -4; anchors.rightMargin: -4 }
                ResizeHandle {
                  theme: root.theme
                  id: resizeBL; mode: 1; anchors.bottom: parent.bottom; anchors.left:  parent.left;  anchors.bottomMargin: -4; anchors.leftMargin:  -4 }
                ResizeHandle {
                  theme: root.theme
                  id: resizeTR; mode: 2; anchors.top:    parent.top;    anchors.right: parent.right; anchors.topMargin:    -4; anchors.rightMargin: -4 }
                ResizeHandle {
                  theme: root.theme
                  id: resizeTL; mode: 3; anchors.top:    parent.top;    anchors.left:  parent.left;  anchors.topMargin:    -4; anchors.leftMargin:  -4 }
            }
        }
    }
}
