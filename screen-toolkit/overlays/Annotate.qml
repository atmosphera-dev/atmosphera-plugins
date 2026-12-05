pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Widgets
import "../utils/Feedback.js" as Feedback
import "../utils/utils.js" as U
import "../utils"
Variants {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    property string imagePath: ""
    property string backgroundPath: ""
    property string _capturePath: ""
    property int _session: 0
    property var    mainInstance: null
    readonly property var pluginApi: mainInstance?.pluginApi
    property var actionPolicy: null
    readonly property bool busy: instances.some(window => window.operationBusy)
    property bool   isVisible: false
    property int    regionX: 0
    property int    regionY: 0
    property int    regionW: 0
    property int    regionH: 0
    property real   zoomScale:  1.0
    property string lastRegion: ""
    property var _primaryScreen: null
    function beginCapture() {
        if (busy || _capturePath) return ""
        const a = TempPaths.path("screen-toolkit-annotate.png")
        _capturePath = backgroundPath === a ? TempPaths.path("screen-toolkit-annotate-next.png") : a
        return _capturePath
    }
    function finishCapture(region, screen, policy) {
        const path = _capturePath
        _capturePath = ""
        if (path && region) parseAndShow(region, path, screen, policy)
    }
    function parseAndShow(regionStr, imgPath, screen, policy) {
        if (busy || _capturePath || !policy?.context.current()) return false
        var parts = regionStr.trim().split(" ")
        if (parts.length < 2) return false
        actionPolicy = policy
        if (imgPath !== backgroundPath) ++_session
        var xy = parts[0].split(",")
        var wh = parts[1].split("x")
        regionX      = parseInt(xy[0]) || 0
        regionY      = parseInt(xy[1]) || 0
        regionW      = parseInt(wh[0]) || 400
        regionH      = parseInt(wh[1]) || 300
        zoomScale    = 1.0
        lastRegion   = regionStr
        imagePath    = imgPath
        _resetToken++
        _primaryScreen = screen ?? Quickshell.screens[0] ?? null
        backgroundPath = imgPath
        isVisible    = true
        return true
    }
    function parseAndShowZoomed(regionStr, imgPath, scale) {
        if (!actionPolicy?.context.current()) return false
        var parts = regionStr.trim().split(" ")
        if (parts.length < 2) return
        var xy = parts[0].split(",")
        var wh = parts[1].split("x")
        regionX     = parseInt(xy[0]) || 0
        regionY     = parseInt(xy[1]) || 0
        regionW     = parseInt(wh[0]) || 400
        regionH     = parseInt(wh[1]) || 300
        zoomScale   = scale
        imagePath   = imgPath
        _resetToken++
        isVisible   = true
    }
    property int _resetToken: 0
    function hide() {
        isVisible      = false
        _primaryScreen = null
        ++_session
    }
    function _annotateOutputDir() {
        var custom = actionPolicy?.settings.screenshotPath ?? ""
        if (custom.trim() !== "") return U.expandPath(custom.trim().replace(/\/$/, ""), Quickshell.env("HOME"))
        return "__auto__"
    }
    model: Quickshell.screens
    delegate: PanelWindow {
        id: overlayWin
        required property ShellScreen modelData
        readonly property bool operationBusy: isSaving || isUploading || zoomProc.running || pixelateProc.running
        function canReadBackground() {
            return isPrimary && root.isVisible && !root._capturePath && !root.busy && root.actionPolicy?.context.current()
        }
        readonly property bool isPrimary: modelData === root._primaryScreen
        screen: modelData
        anchors { top: true; bottom: true; left: true; right: true }
        color:   "transparent"
        visible: root.isVisible
        WlrLayershell.layer:         WlrLayer.Top
        WlrLayershell.keyboardFocus: (root.isVisible && isPrimary)
            ? WlrKeyboardFocus.Exclusive
            : WlrKeyboardFocus.None
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace:     "noctalia-annotate"
        Item { id: fullMask; anchors.fill: parent }
        mask: Region { item: !overlayWin.isPrimary ? null : fullMask }
        readonly property real localX: root.regionX
        readonly property real localY: root.regionY
        property string tool:         "pencil"
        property color  drawColor:    (root.mainInstance?.resultHex ?? "") !== "" ? root.mainInstance.resultHex : "#FF4444"
        property int    drawSize:     3
        property var    strokes:      []
        property var    currentStroke: null
        property bool   drawing:      false
        property bool   textMode:     false
        property bool   isSaving:     false
        property real   textX:        0
        property real   textY:        0
        property bool   pixelImgReady: false
        property bool   showPopover:  false
        property int    _pixelCacheBust: 0
        property real _pendingZoomScale: 1.0
        property real panX:              0.0
        property real panY:              0.0
        property real _panStartX:        0.0
        property real _panStartY:        0.0
        property real _panStartMouseX:   0.0
        property real _panStartMouseY:   0.0
        property bool isPanning:         false
        property var  _savedStrokes:     []
        property var  _redoStack:        []
        property real _tbUserX: -1
        property real _tbUserY: -1
        property real _lastMouseX:  0
        property real _lastMouseY:  0
        property real _speedSmooth: 0
        property bool _cacheValid:      false
        property bool _cacheRebuilding: false
        property int  stepCounter:      1
        property bool   isUploading:      false
        property string shareUrl:         ""
        property bool   showSharePopover: false
        property bool   uploadFailed:     false
        readonly property string _annotateScript: Qt.resolvedUrl("../scripts/annotate.sh").toString().replace("file://", "")
        function _invalidateCache() {
            _cacheValid      = false
            _cacheRebuilding = false
        }
        function _rebuildCache() {
            if (overlayWin._cacheRebuilding) return
            overlayWin._cacheRebuilding = true
            var ctx    = cacheCanvas.getContext("2d")
            var pixUrl = "file://" + TempPaths.path("screen-toolkit-annotate-pixel.png") + "?" + overlayWin._pixelCacheBust
            ctx.clearRect(0, 0, cacheCanvas.width, cacheCanvas.height)
            if (overlayWin.pixelImgReady && !cacheCanvas.isImageLoaded(pixUrl)) {
                cacheCanvas.loadImage(pixUrl)
                overlayWin._cacheRebuilding = false
                return
            }
            for (var i = 0; i < overlayWin.strokes.length; i++)
                overlayWin._drawStrokeToCtx(ctx, overlayWin.strokes[i])
            overlayWin._cacheValid      = true
            overlayWin._cacheRebuilding = false
        }
        function _drawStrokeToCtx(ctx, stroke) {
            ctx.save()
            ctx.strokeStyle = stroke.color
            ctx.fillStyle   = stroke.color
            ctx.lineWidth   = stroke.size
            ctx.lineCap     = "round"
            ctx.lineJoin    = "round"
            ctx.globalAlpha = 1.0
            if (stroke.type === "blur" && !stroke.preview) {
                var bx = Math.min(stroke.x1, stroke.x2)
                var by = Math.min(stroke.y1, stroke.y2)
                var bw = Math.abs(stroke.x2 - stroke.x1)
                var bh = Math.abs(stroke.y2 - stroke.y1)
                if (bw > 0 && bh > 0) {
                    var pixUrl = "file://" + TempPaths.path("screen-toolkit-annotate-pixel.png") + "?" + overlayWin._pixelCacheBust
                    if (cacheCanvas.isImageLoaded(pixUrl)) {
                        ctx.beginPath()
                        ctx.rect(bx, by, bw, bh)
                        ctx.clip()
                        ctx.drawImage(pixUrl, 0, 0, root.regionW, root.regionH)
                    }
                }
            } else if (stroke.type === "pencil" && stroke.points.length > 1) {
                var pts = stroke.points
                for (var si = 1; si < pts.length; si++) {
                    ctx.lineWidth = pts[si].w !== undefined ? pts[si].w : stroke.size
                    ctx.beginPath()
                    if (si === 1) {
                        ctx.moveTo(pts[0].x, pts[0].y)
                        ctx.lineTo(pts[1].x, pts[1].y)
                    } else {
                        var pmx = (pts[si - 2].x + pts[si - 1].x) / 2
                        var pmy = (pts[si - 2].y + pts[si - 1].y) / 2
                        var cmx = (pts[si - 1].x + pts[si].x)     / 2
                        var cmy = (pts[si - 1].y + pts[si].y)     / 2
                        ctx.moveTo(pmx, pmy)
                        ctx.quadraticCurveTo(pts[si - 1].x, pts[si - 1].y, cmx, cmy)
                    }
                    ctx.stroke()
                }
            } else if (stroke.type === "highlighter" && stroke.points.length > 1) {
                var hpts = stroke.points
                ctx.globalAlpha = 0.35
                ctx.lineWidth   = stroke.size * 6
                ctx.lineCap     = "square"
                ctx.beginPath()
                ctx.moveTo(hpts[0].x, hpts[0].y)
                for (var hj = 1; hj < hpts.length - 1; hj++) {
                    var hmx = (hpts[hj].x + hpts[hj + 1].x) / 2
                    var hmy = (hpts[hj].y + hpts[hj + 1].y) / 2
                    ctx.quadraticCurveTo(hpts[hj].x, hpts[hj].y, hmx, hmy)
                }
                ctx.lineTo(hpts[hpts.length - 1].x, hpts[hpts.length - 1].y)
                ctx.stroke()
            } else if (stroke.type === "line") {
                ctx.beginPath()
                ctx.moveTo(stroke.x1, stroke.y1)
                ctx.lineTo(stroke.x2, stroke.y2)
                ctx.stroke()
            } else if (stroke.type === "arrow") {
                var dx    = stroke.x2 - stroke.x1
                var dy    = stroke.y2 - stroke.y1
                var len   = Math.sqrt(dx * dx + dy * dy)
                if (len < 2) { ctx.restore(); return }
                var angle = Math.atan2(dy, dx)
                var hs    = Math.max(stroke.size * 3.5, 10)
                var hw    = Math.PI / 5
                var baseFrac = Math.max(0, 1 - hs / len)
                var bx    = stroke.x1 + dx * baseFrac
                var by    = stroke.y1 + dy * baseFrac
                ctx.beginPath()
                ctx.moveTo(stroke.x1, stroke.y1)
                ctx.lineTo(bx, by)
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(stroke.x2, stroke.y2)
                ctx.lineTo(stroke.x2 - hs * Math.cos(angle - hw),
                           stroke.y2 - hs * Math.sin(angle - hw))
                ctx.lineTo(stroke.x2 - hs * Math.cos(angle + hw),
                           stroke.y2 - hs * Math.sin(angle + hw))
                ctx.closePath()
                ctx.fill()
            } else if (stroke.type === "rect") {
                ctx.beginPath()
                ctx.strokeRect(stroke.x1, stroke.y1,
                               stroke.x2 - stroke.x1, stroke.y2 - stroke.y1)
            } else if (stroke.type === "circle") {
                var rx = Math.abs(stroke.x2 - stroke.x1)
                var ry = Math.abs(stroke.y2 - stroke.y1)
                if (rx > 0 || ry > 0) {
                    ctx.beginPath()
                    ctx.ellipse(stroke.x1, stroke.y1,
                                Math.max(rx, 1), Math.max(ry, 1),
                                0, 0, Math.PI * 2)
                    ctx.stroke()
                }
            } else if (stroke.type === "text") {
                ctx.font = (stroke.size * 5 + 12) + "px sans-serif"
                ctx.fillText(stroke.text, stroke.x1, stroke.y1)
            } else if (stroke.type === "step") {
                var sr       = Math.max(12, stroke.size * 2 + 8)
                var fontSize = Math.max(9,  Math.round(sr * 0.78))
                ctx.beginPath()
                ctx.arc(stroke.x1, stroke.y1, sr, 0, Math.PI * 2)
                ctx.fillStyle = stroke.color
                ctx.fill()
                ctx.fillStyle    = "white"
                ctx.font         = "bold " + fontSize + "px sans-serif"
                ctx.textAlign    = "center"
                ctx.textBaseline = "middle"
                ctx.fillText(String(stroke.step), stroke.x1, stroke.y1)
            } else if (stroke.type === "ruler") {
                var rdx  = stroke.x2 - stroke.x1
                var rdy  = stroke.y2 - stroke.y1
                var rlen = Math.sqrt(rdx * rdx + rdy * rdy)
                if (rlen < 4) { ctx.restore(); return }
                var rang = Math.atan2(rdy, rdx)
                var rpx  = -Math.sin(rang)
                var rpy  =  Math.cos(rang)
                var tick = Math.max(5, stroke.size + 3)
                var rlabel = " " + Math.round(rlen) + " px "
                ctx.save()
                ctx.font = "bold 10px sans-serif"
                var rtw = ctx.measureText(rlabel).width
                ctx.restore()
                var rmx  = (stroke.x1 + stroke.x2) / 2
                var rmy  = (stroke.y1 + stroke.y2) / 2
                var cosa = Math.cos(rang)
                var sina = Math.sin(rang)
                var halfGap = rtw / 2 + 2
                var doBreak = rlen > rtw + 20
                ctx.beginPath()
                ctx.moveTo(stroke.x1, stroke.y1)
                if (doBreak)
                    ctx.lineTo(rmx - halfGap * cosa, rmy - halfGap * sina)
                else
                    ctx.lineTo(stroke.x2, stroke.y2)
                ctx.stroke()
                if (doBreak) {
                    ctx.beginPath()
                    ctx.moveTo(rmx + halfGap * cosa, rmy + halfGap * sina)
                    ctx.lineTo(stroke.x2, stroke.y2)
                    ctx.stroke()
                }
                ctx.beginPath()
                ctx.moveTo(stroke.x1 - rpx * tick, stroke.y1 - rpy * tick)
                ctx.lineTo(stroke.x1 + rpx * tick, stroke.y1 + rpy * tick)
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(stroke.x2 - rpx * tick, stroke.y2 - rpy * tick)
                ctx.lineTo(stroke.x2 + rpx * tick, stroke.y2 + rpy * tick)
                ctx.stroke()
                if (doBreak) {
                    ctx.save()
                    ctx.translate(rmx, rmy)
                    ctx.rotate(rang)
                    ctx.font         = "bold 10px sans-serif"
                    ctx.fillStyle    = stroke.color
                    ctx.textAlign    = "center"
                    ctx.textBaseline = "middle"
                    ctx.fillText(rlabel, 0, 0)
                    ctx.restore()
                }
            }
            ctx.restore()
        }
        function requestZoom(scale) {
            if (!canReadBackground()) return false
            var region = root.lastRegion
            if (region === "") return
            if (scale === 1.0) {
                overlayWin.strokes       = overlayWin._savedStrokes.slice()
                overlayWin._savedStrokes = []
                overlayWin.panX          = 0.0
                overlayWin.panY          = 0.0
                var restoredCount = 1
                for (var ri = 0; ri < overlayWin.strokes.length; ri++)
                    if (overlayWin.strokes[ri].type === "step") restoredCount++
                overlayWin.stepCounter = restoredCount
                root.parseAndShow(region, root.backgroundPath, root._primaryScreen, root.actionPolicy)
                _invalidateCache()
                drawCanvas.requestPaint()
                return
            }
            if (root.zoomScale === 1.0) {
                overlayWin._savedStrokes = overlayWin.strokes.slice()
                overlayWin.strokes       = []
                overlayWin.currentStroke = null
                overlayWin.stepCounter   = 1
            }
            _pendingZoomScale = scale
            zoomProc.actionPolicy = root.actionPolicy
            zoomProc.session = root._session
            overlayWin.panX   = 0.0
            overlayWin.panY   = 0.0
            var newW = Math.round(root.regionW * scale)
            var newH = Math.round(root.regionH * scale)
            zoomProc.exec({ command: [
                "magick", root.backgroundPath, "-resize", newW + "x" + newH + "!",
                TempPaths.path("screen-toolkit-annotate-zoom.png")
            ]})
        }
        ToolProcess {
            id: pixelateProc
            onExited: (code) => {
                if (!root.isVisible) return
                if (code === 0) {
                    overlayWin._pixelCacheBust++
                    overlayWin.pixelImgReady = false
                    overlayWin.pixelImgReady = true
                }
            }
        }
        property string _lastPreparedPath: ""
        function preparePixelImage() {
            if (!root.isVisible || root._capturePath || pixelateProc.running) return
            var basePath = root.backgroundPath
            if (basePath === overlayWin._lastPreparedPath && overlayWin.pixelImgReady) {
                drawCanvas.requestPaint()
                return
            }
            overlayWin._lastPreparedPath = basePath
            pixelImgReady = false
            pixelateProc.exec({ command: [
                "magick", basePath, "-scale", "5%", "-scale", "2000%",
                TempPaths.path("screen-toolkit-annotate-pixel.png")
            ]})
        }
        onPixelImgReadyChanged: {
            if (pixelImgReady) {
                var stale = "file://" + TempPaths.path("screen-toolkit-annotate-pixel.png") + "?"
                    + (overlayWin._pixelCacheBust - 1)
                cacheCanvas.unloadImage(stale)
                drawCanvas.unloadImage(stale)
                _invalidateCache()
                drawCanvas.requestPaint()
            }
        }
        ToolProcess {
            id: zoomProc
            property var actionPolicy: null
            property int session: -1
            onExited: (code) => {
                if (session !== root._session || !root.isVisible || actionPolicy !== root.actionPolicy || !actionPolicy?.context.current()) return
                if (code === 0) {
                    root.parseAndShowZoomed(
                        root.lastRegion,
                        TempPaths.path("screen-toolkit-annotate-zoom.png"),
                        overlayWin._pendingZoomScale)
                }
            }
        }
        ToolProcess {
            id: copyProc
            property var actionPolicy: null
            property int session: -1
            onRunningChanged: if (!running) overlayWin.isSaving = false
            onExited: (code) => {
                overlayWin.isSaving = false
                if (actionPolicy !== root.actionPolicy || !actionPolicy?.context.current()) return
                if (code === 0) {
                    const sameView = overlayWin.shareCurrent(session, actionPolicy) && overlayWin.isPrimary
                    Feedback.showCompletion(root.pluginApi, fullMask, sameView, { kind: "notice", title: root.pluginApi?.tr("annotate.copied"), icon: "copy" })
                    if (sameView) root.hide()
                } else {
                    Feedback.showCompletion(root.pluginApi, fullMask, overlayWin.shareCurrent(session, actionPolicy) && overlayWin.isPrimary, { kind: "error", title: root.pluginApi?.tr("annotate.copyFailed") })
                }
            }
        }
        ToolProcess {
            id: clipFlattenProc
            property var actionPolicy: null
            property int session: -1
            onRunningChanged: if (!running) overlayWin.isSaving = false
            onExited: (code) => {
                overlayWin.isSaving = false
                if (actionPolicy !== root.actionPolicy || !actionPolicy?.context.current()) return
                if (code === 0) {
                    const sameView = overlayWin.shareCurrent(session, actionPolicy) && overlayWin.isPrimary
                    Feedback.showCompletion(root.pluginApi, fullMask, sameView, { kind: "notice", title: root.pluginApi?.tr("annotate.copied"), icon: "copy" })
                    if (sameView) root.hide()
                } else {
                    Feedback.showCompletion(root.pluginApi, fullMask, overlayWin.shareCurrent(session, actionPolicy) && overlayWin.isPrimary, { kind: "error", title: root.pluginApi?.tr("annotate.copyFailed") })
                }
            }
        }
        ToolProcess {
            id: saveFileProc
            property var actionPolicy: null
            property int session: -1
            onRunningChanged: if (!running) overlayWin.isSaving = false
            stdout: StdioCollector {}
            onExited: (code) => {
                overlayWin.isSaving = false
                if (actionPolicy !== root.actionPolicy || !actionPolicy?.context.current()) return
                if (code === 0) {
                    var dest = saveFileProc.stdout.text.trim()
                    const sameView = overlayWin.shareCurrent(session, actionPolicy) && overlayWin.isPrimary
                    Feedback.showCompletion(root.pluginApi, fullMask, sameView, {
                        kind: "notice", title: root.pluginApi?.tr("annotate.savedTo", { dest: dest }),
                        description: dest, icon: "device-floppy"
                    })
                    if (sameView) root.hide()
                } else {
                    Feedback.showCompletion(root.pluginApi, fullMask, overlayWin.shareCurrent(session, actionPolicy) && overlayWin.isPrimary, { kind: "error", title: root.pluginApi?.tr("annotate.saveFileFailed") })
                }
            }
        }
        Shortcut {
            sequence: "Escape"
            onActivated: {
                if (overlayWin.isSaving) return
                overlayWin.strokes = []
                _invalidateCache()
                root.hide()
            }
        }
        Shortcut {
            sequence: "Ctrl+C"
            onActivated: {
                if (overlayWin.isSaving || !overlayWin.isPrimary) return
                overlayWin.flattenAndCopy()
            }
        }
        ToolProcess {
            id: flattenForShareProc
            property var actionPolicy: null
            property int session: -1
            onRunningChanged: if (!running && !uploadProc.running) overlayWin.isUploading = false
            onExited: (code) => {
                if (!overlayWin.shareCurrent(session, actionPolicy)) { overlayWin.isUploading = false; return }
                if (code !== 0) {
                    overlayWin.isUploading  = false
                    overlayWin.uploadFailed = true
                    return
                }
                overlayWin._doUpload(TempPaths.path("screen-toolkit-share.png"), actionPolicy, session)
            }
        }
        ToolProcess {
            id: uploadProc
            property var actionPolicy: null
            property int session: -1
			onRunningChanged: if (!running) overlayWin.isUploading = false
			stdout: StdioCollector {}
			onExited: (code) => {
				overlayWin.isUploading = false
				if (!overlayWin.shareCurrent(session, actionPolicy)) return
				var skipPop = actionPolicy.settings.shareSkipPopover ?? false
				if (code === 0) {
					var url = uploadProc.stdout.text.trim()
					if (url.startsWith("http")) {
						overlayWin.shareUrl     = url
						overlayWin.uploadFailed = false
						if (skipPop) {
							overlayWin.showSharePopover = false
							wlCopyUrlProc.exec({ command: ["bash", "-c",
								"printf '%s' " + U.shellEscape(url) + " | wl-copy"] })
							root.pluginApi?.showToast?.(fullMask, {
								kind: "notice", title: root.pluginApi?.tr("annotate.shareUrl"),
								description: url, icon: "link"
							})
						}
						return
					}
					// code 0 but no valid URL — treat as code 5
					code = 5
				}
				// failure path
				overlayWin.uploadFailed = true
				overlayWin.shareUrl     = ""
				const keyMap = {
					1: "share-bad-args",
					2: "share-file-not-found",
					3: "share-missing-dep",
					4: "share-request-failed",
					5: "share-invalid-response",
					6: "share-file-too-large"
				}
				var msgKey = "messages." + (keyMap[code] ?? "share-unknown-error")
				var msg    = root.mainInstance?.pluginApi?.tr(msgKey)
				if (skipPop) {
					overlayWin.showSharePopover = false
					root.pluginApi?.showToast?.(fullMask, { kind: "error", title: msg })
				} else {
					// popover is open — it already shows uploadFailed state,
					// but also fire a toast so the user knows why
					root.pluginApi?.showToast?.(fullMask, { kind: "error", title: msg })
				}
			}
		}
        ToolProcess { id: wlCopyUrlProc }
        Connections {
            target: root
            function onBackgroundPathChanged() {
                if (overlayWin.isPrimary && root.isVisible) overlayWin.preparePixelImage()
            }
            function onIsVisibleChanged() {
                if (!overlayWin.isPrimary) return
                if (!root.isVisible) {
                    overlayWin.strokes           = []
                    overlayWin._savedStrokes     = []
                    overlayWin._redoStack        = []
                    overlayWin.currentStroke     = null
                    overlayWin.drawing           = false
                    overlayWin.textMode          = false
                    overlayWin.showPopover       = false
                    overlayWin.pixelImgReady     = false
                    overlayWin._lastPreparedPath = ""
                    overlayWin.panX              = 0.0
                    overlayWin.panY              = 0.0
                    overlayWin.isPanning         = false
                    overlayWin._cacheValid       = false
                    overlayWin._tbUserX          = -1
                    overlayWin._tbUserY          = -1
                    overlayWin.stepCounter       = 1
                    overlayWin.shareUrl          = ""
                    overlayWin.showSharePopover  = false
                    overlayWin.uploadFailed      = false
                    var pixUrl = "file://" + TempPaths.path("screen-toolkit-annotate-pixel.png") + "?"
                        + overlayWin._pixelCacheBust
                    cacheCanvas.unloadImage(pixUrl)
                    drawCanvas.unloadImage(pixUrl)
                    drawCanvas.requestPaint()
                } else {
                    overlayWin.preparePixelImage()
                }
            }
        }
        Rectangle {
            visible: overlayWin.isPrimary
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.55)
            MouseArea {
                anchors.fill: parent
                onClicked: (mouse) => {
                    var ix = overlayWin.localX
                    var iy = overlayWin.localY
                    var iw = root.regionW
                    var ih = root.regionH
                    var inRegion  = mouse.x >= ix && mouse.x <= ix + iw
                                 && mouse.y >= iy && mouse.y <= iy + ih
                    var inToolbar = mouse.x >= toolbar.x && mouse.x <= toolbar.x + toolbar.width
                                 && mouse.y >= toolbar.y && mouse.y <= toolbar.y + toolbar.height
                    var inPopover = (overlayWin.showPopover
                                 && mouse.x >= popover.x && mouse.x <= popover.x + popover.width
                                 && mouse.y >= popover.y && mouse.y <= popover.y + popover.height)
                                 || (overlayWin.showSharePopover
                                 && mouse.x >= sharePopover.x && mouse.x <= sharePopover.x + sharePopover.width
                                 && mouse.y >= sharePopover.y && mouse.y <= sharePopover.y + sharePopover.height)
                    if (!inRegion && !inToolbar && !inPopover) {
                        overlayWin.strokes = []
                        _invalidateCache()
                        root.hide()
                    }
                }
            }
        }
        Rectangle {
			id: sharePopover
			visible: overlayWin.isPrimary && overlayWin.showSharePopover
			z: 20
			radius: root.theme.radiusL
			color: root.theme.mSurface
			border.color: root.theme.capsuleBorderColor
			border.width: root.theme.capsuleBorderWidth
			height: 44
			width: overlayWin.isUploading
				? (_spLoadRow.implicitWidth + root.theme.marginM * 2)
				: overlayWin.uploadFailed
					? (_spErrRow.implicitWidth + root.theme.marginM * 2)
					: (_spSuccRow.implicitWidth + root.theme.marginM * 2)
			x: Math.max(root.theme.marginS, Math.min(
				toolbar.x + (toolbar.width - width) / 2,
				overlayWin.width - width - root.theme.marginS
			))
			y: toolbar.useVertical
				? Math.max(root.theme.marginS, Math.min(
					toolbar.y + (toolbar.height - height) / 2,
					overlayWin.height - height - root.theme.marginS
				))
				: (toolbar.y >= height + root.theme.marginS
					? toolbar.y - height - root.theme.marginXS
					: toolbar.y + toolbar.height + root.theme.marginXS)
            Row {
                id: _spLoadRow
                anchors.centerIn: parent
                spacing: root.theme.marginS
                visible: overlayWin.isUploading
                AtmoIcon {
                    icon: "upload"; color: root.theme.mOnSurfaceVariant
                    anchors.verticalCenter: parent.verticalCenter
                }
                NText {
                    text:      root.mainInstance?.pluginApi?.tr("annotate.sharing")
                    color:     root.theme.mOnSurface
                    pointSize: root.theme.fontSizeS
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
            Row {
                id: _spSuccRow
                anchors.centerIn: parent
                spacing: root.theme.marginXS
                visible: !overlayWin.isUploading && !overlayWin.uploadFailed && overlayWin.shareUrl !== ""
                AtmoIcon {
                    icon: "link"; color: root.theme.mPrimary
                    anchors.verticalCenter: parent.verticalCenter
                }
                NText {
                    text:      overlayWin.shareUrl
                    color:     root.theme.mOnSurface
                    pointSize: root.theme.fontSizeXS
                    width:     Math.min(implicitWidth, 260)
                    elide:     Text.ElideMiddle
                    anchors.verticalCenter: parent.verticalCenter
                }
                Rectangle {
                    width: 28; height: 28; radius: root.theme.radiusS
                    color: _copyUrlMA.containsMouse ? root.theme.mHover : "transparent"
                    anchors.verticalCenter: parent.verticalCenter
                    AtmoIcon {
                        anchors.centerIn: parent
                        icon:  "copy"
                        color: _copyUrlMA.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
                    }
                    MouseArea {
                        id: _copyUrlMA
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            overlayWin.showSharePopover = false
                            wlCopyUrlProc.exec({ command: ["bash", "-c",
                                "printf '%s' " + U.shellEscape(overlayWin.shareUrl) + " | wl-copy"] })
                            root.pluginApi?.showToast?.(fullMask, {
                                kind: "notice", title: root.pluginApi?.tr("annotate.shareUrl"),
                                description: overlayWin.shareUrl, icon: "link"
                            })
                        }
                        onEntered: root.pluginApi?.showTooltip?.(parent, root.pluginApi?.tr("annotate.sharePopoverCopy"))
                        onExited:  root.pluginApi?.hideTooltip?.(parent)
                    }
                }
            }
            Row {
                id: _spErrRow
                anchors.centerIn: parent
                spacing: root.theme.marginS
                visible: !overlayWin.isUploading && overlayWin.uploadFailed
                AtmoIcon {
                    icon: "alert-circle"; color: root.theme.mError
                    anchors.verticalCenter: parent.verticalCenter
                }
                NText {
                    text:      root.mainInstance?.pluginApi?.tr("annotate.shareFailed")
                    color:     root.theme.mOnSurface
                    pointSize: root.theme.fontSizeS
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
        Item {
            id: captureRoot
            visible: overlayWin.isPrimary
            x: overlayWin.localX
            y: overlayWin.localY
            width:  root.regionW
            height: root.regionH
            clip:   true
            Image {
                id: imgLoader
                width:  root.zoomScale > 1.0 ? root.regionW * root.zoomScale : root.regionW
                height: root.zoomScale > 1.0 ? root.regionH * root.zoomScale : root.regionH
                x: root.zoomScale > 1.0
                   ? Math.max(root.regionW - width,  Math.min(0, (root.regionW - width)  / 2 + overlayWin.panX))
                   : 0
                y: root.zoomScale > 1.0
                   ? Math.max(root.regionH - height, Math.min(0, (root.regionH - height) / 2 + overlayWin.panY))
                   : 0
                source: root.isVisible && overlayWin.isPrimary
                    ? "file://" + root.imagePath + "?v=" + root._resetToken
                    : ""
                fillMode: Image.Stretch
                cache:    false
                smooth:   true
            }
            Repeater {
                model: overlayWin.strokes.filter(s => s.type === "blur" && !s.preview)
                delegate: Item {
                    required property var modelData
                    x:      Math.min(modelData.x1, modelData.x2)
                    y:      Math.min(modelData.y1, modelData.y2)
                    width:  Math.abs(modelData.x2 - modelData.x1)
                    height: Math.abs(modelData.y2 - modelData.y1)
                    clip:   true
                    Image {
                        x: -parent.x; y: -parent.y
                        width:  root.regionW
                        height: root.regionH
                        source: overlayWin.pixelImgReady
                            ? "file://" + TempPaths.path("screen-toolkit-annotate-pixel.png") + "?" + overlayWin._pixelCacheBust
                            : ""
                        fillMode: Image.Stretch
                        cache:    false
                        smooth:   false
                    }
                }
            }
        }
        Rectangle {
            visible: overlayWin.isPrimary
                  && root.zoomScale <= 1.0
                  && overlayWin.drawing
                  && overlayWin.currentStroke !== null
                  && overlayWin.currentStroke.type === "blur"
            x: overlayWin.localX
                + (overlayWin.currentStroke ? Math.min(overlayWin.currentStroke.x1, overlayWin.currentStroke.x2) : 0)
            y: overlayWin.localY
                + (overlayWin.currentStroke ? Math.min(overlayWin.currentStroke.y1, overlayWin.currentStroke.y2) : 0)
            width:  overlayWin.currentStroke ? Math.abs(overlayWin.currentStroke.x2 - overlayWin.currentStroke.x1) : 0
            height: overlayWin.currentStroke ? Math.abs(overlayWin.currentStroke.y2 - overlayWin.currentStroke.y1) : 0
            color:        "transparent"
            border.color: "#ffffff"
            border.width: root.theme.borderM
            opacity:      0.8
        }
        Rectangle {
            visible: overlayWin.isPrimary && root.zoomScale > 1.0
            x:      overlayWin.localX + root.regionW - width - root.theme.marginXS
            y:      overlayWin.localY + root.theme.marginXS
            width:  zoomBadgeRow.implicitWidth + root.theme.marginS * 2
            height: 22
            radius: root.theme.radiusS
            color:  root.theme.mPrimary
            Row {
                id: zoomBadgeRow
                anchors.centerIn: parent
                spacing: root.theme.marginXS
                AtmoIcon { icon: "zoom-in"; color: root.theme.mOnPrimary }
                NText {
                    text:      root.mainInstance?.pluginApi?.tr("annotate.zoomViewOnly", { scale: Math.round(root.zoomScale) })
                    color:     root.theme.mOnPrimary
                    pointSize: root.theme.fontSizeXS
                }
            }
        }
        Canvas {
            id: cacheCanvas
            width:   overlayWin.isPrimary ? root.regionW : 0
            height:  overlayWin.isPrimary ? root.regionH : 0
            visible: false
            onImageLoaded: {
                overlayWin._rebuildCache()
                drawCanvas.requestPaint()
            }
        }
        Canvas {
            id: drawCanvas
            visible: overlayWin.isPrimary && root.zoomScale <= 1.0
            x:      overlayWin.localX
            y:      overlayWin.localY
            width:  overlayWin.isPrimary ? root.regionW : 0
            height: overlayWin.isPrimary ? root.regionH : 0
            onImageLoaded: requestPaint()
            onPaint: {
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                if (!overlayWin._cacheValid) overlayWin._rebuildCache()
                ctx.drawImage(cacheCanvas, 0, 0)
                if (overlayWin.currentStroke && overlayWin.drawing)
                    overlayWin._drawStrokeToCtx(ctx, overlayWin.currentStroke)
            }
            function eraseAt(ex, ey) {
                var r  = overlayWin.drawSize * 12
                var r2 = r * r
                function seg2(px, py, ax, ay, bx, by) {
                    var sdx = bx - ax, sdy = by - ay
                    var l2  = sdx * sdx + sdy * sdy
                    if (l2 === 0) {
                        var ex2 = px - ax, ey2 = py - ay
                        return ex2 * ex2 + ey2 * ey2
                    }
                    var t  = Math.max(0, Math.min(1, ((px - ax) * sdx + (py - ay) * sdy) / l2))
                    var nx = ax + t * sdx - px
                    var ny = ay + t * sdy - py
                    return nx * nx + ny * ny
                }
                for (var i = overlayWin.strokes.length - 1; i >= 0; i--) {
                    var s   = overlayWin.strokes[i]
                    var hit = false
                    if (s.points) {
                        for (var p = 0; p < s.points.length; p++) {
                            var pdx = s.points[p].x - ex
                            var pdy = s.points[p].y - ey
                            if (pdx * pdx + pdy * pdy < r2) { hit = true; break }
                        }
                    } else if (s.type === "line" || s.type === "arrow" || s.type === "ruler") {
                        hit = seg2(ex, ey, s.x1, s.y1, s.x2, s.y2) < r2
                    } else if (s.type === "rect" || s.type === "blur") {
                        var lx  = Math.min(s.x1, s.x2); var rx2 = Math.max(s.x1, s.x2)
                        var ty  = Math.min(s.y1, s.y2); var by2  = Math.max(s.y1, s.y2)
                        hit = seg2(ex, ey, lx,  ty,  rx2, ty)  < r2
                           || seg2(ex, ey, rx2, ty,  rx2, by2) < r2
                           || seg2(ex, ey, rx2, by2, lx,  by2) < r2
                           || seg2(ex, ey, lx,  by2, lx,  ty)  < r2
                    } else if (s.type === "circle") {
                        var cdx  = ex - s.x1
                        var cdy  = ey - s.y1
                        var erx  = Math.max(Math.abs(s.x2 - s.x1), 1)
                        var ery  = Math.max(Math.abs(s.y2 - s.y1), 1)
                        var norm = Math.sqrt((cdx / erx) * (cdx / erx) + (cdy / ery) * (cdy / ery))
                        hit = Math.abs(norm - 1.0) < (r / Math.max(erx, ery))
                    } else if (s.type === "text") {
                        var tdx = ex - s.x1
                        var tdy = ey - s.y1
                        hit = tdx * tdx + tdy * tdy < r2 * 4
                    } else if (s.type === "step") {
                        var stepDx = ex - s.x1
                        var stepDy = ey - s.y1
                        var sr     = Math.max(10, s.size * 1.5 + 9)
                        hit = stepDx * stepDx + stepDy * stepDy < sr * sr * 1.5
                    }
                    if (hit) {
                        var arr = overlayWin.strokes.slice()
                        arr.splice(i, 1)
                        overlayWin.strokes     = toolbar._reindexSteps(arr)
                        overlayWin.stepCounter = overlayWin.strokes.filter(s => s.type === "step").length + 1
                        overlayWin._invalidateCache()
                        requestPaint()
                        return
                    }
                }
            }
            MouseArea {
                anchors.fill:    parent
                hoverEnabled:    true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape:     overlayWin.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor
                onPressed: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        overlayWin.drawing       = false
                        overlayWin.currentStroke = null
                        drawCanvas.eraseAt(mouse.x, mouse.y)
                        return
                    }
                    overlayWin.showPopover      = false
                    overlayWin.showSharePopover = false
                    if (overlayWin.tool === "step") {
                        var stepStroke = {
                            type:  "step",
                            color: overlayWin.drawColor.toString(),
                            size:  overlayWin.drawSize,
                            x1:    mouse.x,
                            y1:    mouse.y,
                            step:  overlayWin.stepCounter
                        }
                        overlayWin.stepCounter++
                        var ss = overlayWin.strokes.slice()
                        ss.push(stepStroke)
                        overlayWin.strokes    = ss
                        overlayWin._redoStack = []
                        var sctx = cacheCanvas.getContext("2d")
                        overlayWin._drawStrokeToCtx(sctx, stepStroke)
                        overlayWin._cacheValid = true
                        drawCanvas.requestPaint()
                        return
                    }
                    if (overlayWin.tool === "text") {
                        overlayWin.textX = mouse.x
                        overlayWin.textY = mouse.y
                        overlayWin.textMode = true
                        textInput.text = ""
                        textInput.forceActiveFocus()
                        return
                    }
                    overlayWin.drawing = true
                    var col = overlayWin.drawColor.toString()
                    if (overlayWin.tool === "pencil" || overlayWin.tool === "highlighter") {
                        overlayWin._lastMouseX  = mouse.x
                        overlayWin._lastMouseY  = mouse.y
                        overlayWin._speedSmooth = overlayWin.drawSize
                        overlayWin.currentStroke = {
                            type:   overlayWin.tool,
                            color:  col,
                            size:   overlayWin.drawSize,
                            points: [{ x: mouse.x, y: mouse.y, w: overlayWin.drawSize }]
                        }
                    } else if (overlayWin.tool === "blur") {
                        overlayWin.currentStroke = {
                            type: "blur", color: col, size: overlayWin.drawSize,
                            x1: mouse.x, y1: mouse.y, x2: mouse.x, y2: mouse.y, preview: true
                        }
                    } else {
                        overlayWin.currentStroke = {
                            type: overlayWin.tool, color: col, size: overlayWin.drawSize,
                            x1: mouse.x, y1: mouse.y, x2: mouse.x, y2: mouse.y
                        }
                    }
                }
                onPositionChanged: (mouse) => {
                    if (mouse.buttons & Qt.RightButton) {
                        overlayWin.drawing       = false
                        overlayWin.currentStroke = null
                        drawCanvas.eraseAt(mouse.x, mouse.y)
                        return
                    }
                    if (!overlayWin.drawing || !overlayWin.currentStroke) return
                    if (overlayWin.tool === "pencil" || overlayWin.tool === "highlighter") {
                        var s    = overlayWin.currentStroke
                        var pts  = s.points.slice()
                        var newW = s.size
                        if (s.type === "pencil") {
                            var ddx   = mouse.x - overlayWin._lastMouseX
                            var ddy   = mouse.y - overlayWin._lastMouseY
                            var speed = Math.sqrt(ddx * ddx + ddy * ddy)
                            overlayWin._speedSmooth = overlayWin._speedSmooth * 0.7 + speed * 0.3
                            var minW = Math.max(1, s.size * 0.35)
                            var maxW = s.size * 1.6
                            var t    = Math.min(overlayWin._speedSmooth, 20) / 20
                            newW = maxW - t * (maxW - minW)
                        }
                        overlayWin._lastMouseX = mouse.x
                        overlayWin._lastMouseY = mouse.y
                        pts.push({ x: mouse.x, y: mouse.y, w: newW })
                        if (pts.length > 2000) {
                            var committed = overlayWin.strokes.slice()
                            committed.push({ type: s.type, color: s.color, size: s.size, points: pts })
                            overlayWin.strokes       = committed
                            overlayWin._redoStack    = []
                            overlayWin.currentStroke = {
                                type: s.type, color: s.color, size: s.size,
                                points: [pts[pts.length - 1]]
                            }
                            overlayWin._invalidateCache()
                            drawCanvas.requestPaint()
                            return
                        }
                        overlayWin.currentStroke = { type: s.type, color: s.color, size: s.size, points: pts }
                    } else {
                        overlayWin.currentStroke = {
                            type:    overlayWin.currentStroke.type,
                            color:   overlayWin.currentStroke.color,
                            size:    overlayWin.currentStroke.size,
                            x1:      overlayWin.currentStroke.x1,
                            y1:      overlayWin.currentStroke.y1,
                            x2:      mouse.x,
                            y2:      mouse.y,
                            preview: true
                        }
                    }
                    drawCanvas.requestPaint()
                }
                onReleased: (mouse) => {
                    if (mouse.button === Qt.RightButton) return
                    if (!overlayWin.drawing || !overlayWin.currentStroke) return
                    overlayWin.drawing = false
                    var stroke = overlayWin.currentStroke
                    if (stroke.type === "blur")
                        stroke = {
                            type: "blur", color: stroke.color, size: stroke.size,
                            x1: stroke.x1, y1: stroke.y1, x2: stroke.x2, y2: stroke.y2,
                            preview: false
                        }
                    var s = overlayWin.strokes.slice()
                    s.push(stroke)
                    overlayWin.strokes    = s
                    overlayWin._redoStack = []
                    var cctx = cacheCanvas.getContext("2d")
                    overlayWin._drawStrokeToCtx(cctx, stroke)
                    overlayWin._cacheValid   = true
                    overlayWin.currentStroke = null
                    drawCanvas.requestPaint()
                }
            }
            TextInput {
                id: textInput
                visible:        overlayWin.textMode
                x:              overlayWin.textX
                y:              overlayWin.textY - height
                width:          Math.min(300, drawCanvas.width - x - 4)
                color:          overlayWin.drawColor
                font.pixelSize: overlayWin.drawSize * 5 + 12
                font.bold:      true
                Keys.onReturnPressed: commitText()
                Keys.onEscapePressed: { overlayWin.textMode = false; text = "" }
                function commitText() {
                    if (text.trim() !== "") {
                        var stroke = {
                            type:  "text",
                            color: overlayWin.drawColor.toString(),
                            size:  overlayWin.drawSize,
                            x1:    overlayWin.textX,
                            y1:    overlayWin.textY,
                            text:  text
                        }
                        var s = overlayWin.strokes.slice()
                        s.push(stroke)
                        overlayWin.strokes    = s
                        overlayWin._redoStack = []
                        var cctx = cacheCanvas.getContext("2d")
                        overlayWin._drawStrokeToCtx(cctx, stroke)
                        overlayWin._cacheValid = true
                        drawCanvas.requestPaint()
                    }
                    overlayWin.textMode = false
                    text = ""
                }
            }
        }
        MouseArea {
            visible:      overlayWin.isPrimary && root.zoomScale > 1.0
            x:            overlayWin.localX
            y:            overlayWin.localY
            width:        root.regionW
            height:       root.regionH
            hoverEnabled: true
            cursorShape:  overlayWin.isPanning ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            onPressed: (mouse) => {
                overlayWin.isPanning       = true
                overlayWin._panStartX      = overlayWin.panX
                overlayWin._panStartY      = overlayWin.panY
                overlayWin._panStartMouseX = mouse.x
                overlayWin._panStartMouseY = mouse.y
            }
            onPositionChanged: (mouse) => {
                if (!overlayWin.isPanning) return
                overlayWin.panX = overlayWin._panStartX + (mouse.x - overlayWin._panStartMouseX)
                overlayWin.panY = overlayWin._panStartY + (mouse.y - overlayWin._panStartMouseY)
            }
            onReleased: overlayWin.isPanning = false
        }
        Rectangle {
            id: toolbar
            visible: overlayWin.isPrimary
            readonly property real spaceBelow: overlayWin.height - (overlayWin.localY + root.regionH)
            readonly property real spaceAbove: overlayWin.localY
            readonly property real spaceRight: overlayWin.width  - (overlayWin.localX + root.regionW)
            readonly property bool useVertical: spaceBelow < 56 && spaceAbove < 52
            width:  useVertical ? 56 : (toolbarContent.implicitWidth + root.theme.marginS * 2)
            height: useVertical ? (toolbarContent.implicitHeight + root.theme.marginS * 2) : 52
            readonly property real _autoX: useVertical
                ? (spaceRight >= 56
                    ? Math.min(overlayWin.localX + root.regionW + root.theme.marginS, overlayWin.width - width - root.theme.marginS)
                    : Math.max(root.theme.marginS, overlayWin.localX - width - root.theme.marginS))
                : Math.max(root.theme.marginS, Math.min(overlayWin.localX + (root.regionW - width) / 2, overlayWin.width - width - root.theme.marginS))
            readonly property real _autoY: useVertical
                ? Math.max(root.theme.marginS, Math.min(overlayWin.localY + (root.regionH - height) / 2, overlayWin.height - height - root.theme.marginS))
                : (spaceBelow >= 56
                    ? overlayWin.localY + root.regionH + root.theme.marginS
                    : Math.max(root.theme.marginS, overlayWin.localY - height - root.theme.marginS))
            x: overlayWin._tbUserX >= 0
               ? Math.max(0, Math.min(overlayWin.width  - width,  overlayWin._tbUserX))
               : _autoX
            y: overlayWin._tbUserY >= 0
               ? Math.max(0, Math.min(overlayWin.height - height, overlayWin._tbUserY))
               : _autoY
            radius:       root.theme.radiusL
            color:        root.theme.mSurface
            border.color: root.theme.capsuleBorderColor
            border.width: root.theme.capsuleBorderWidth
            component ToolbarSeparator: Rectangle {
                id: themeToolbarSeparator
                property var theme
                readonly property bool vertical: toolbar.useVertical
                width:   vertical ? 28 : themeToolbarSeparator.theme.borderS
                height:  vertical ? themeToolbarSeparator.theme.borderS : 28
                color:   themeToolbarSeparator.theme.mOnSurfaceVariant
                opacity: 0.3
                anchors.horizontalCenter: vertical ? parent.horizontalCenter : undefined
                anchors.verticalCenter:   vertical ? undefined               : parent.verticalCenter
            }
            component ToolBtn: Rectangle {
                property var theme
                id: toolButton
                required property var modelData
                property string toolId:   ""
                property string iconName: ""
                property string tip:      ""
                width:   34; height: 34
                radius:  toolButton.theme.radiusS
                opacity: root.zoomScale > 1.0 ? 0.35 : 1.0
                color:   overlayWin.tool === toolId
                    ? toolButton.theme.mPrimary
                    : (tbHover.containsMouse ? toolButton.theme.mHover : "transparent")
                AtmoIcon {
                    anchors.centerIn: parent
                    icon:  iconName
                    color: overlayWin.tool === toolId ? toolButton.theme.mOnPrimary
                         : tbHover.containsMouse      ? toolButton.theme.mOnHover
                         : toolButton.theme.mOnSurface
                }
                MouseArea {
                    id: tbHover
                    anchors.fill:  parent
                    hoverEnabled:  true
                    cursorShape:   Qt.PointingHandCursor
                    enabled:       root.zoomScale <= 1.0
                    onClicked: {
                        if (overlayWin.textMode) textInput.commitText()
                        overlayWin.tool     = toolId
                        overlayWin.textMode = false
                    }
                    onEntered: root.pluginApi?.showTooltip?.(parent, toolButton.tip)
                    onExited:  root.pluginApi?.hideTooltip?.(parent)
                }
            }
                        component ZoomBtn: Rectangle {
                          property var theme
                id: zoomButton
                property string iconName:   ""
                property string tip:        ""
                property bool   btnEnabled: true
                width:   28
                height:  34
                radius:  zoomButton.theme.radiusS
                color:   zbHover.containsMouse ? zoomButton.theme.mHover : "transparent"
                enabled: btnEnabled
                opacity: enabled ? 1.0 : 0.3
                signal clicked()
                AtmoIcon {
                    anchors.centerIn: parent
                    icon:  iconName
                    color: zbHover.containsMouse ? zoomButton.theme.mOnHover : zoomButton.theme.mOnSurface
                }
                MouseArea {
                    id:           zbHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    parent.clicked()
                    onEntered:    root.pluginApi?.showTooltip?.(parent, zoomButton.tip)
                    onExited:     root.pluginApi?.hideTooltip?.(parent)
                }
            }
            component ActionBtn: Rectangle {
                property var theme
                id: actionButton
                property string iconName: ""
                property string tip:      ""
                property bool   danger:   false
                property bool   disabled: false
                width:   34
                height:  34
                radius:  actionButton.theme.radiusS
                opacity: disabled ? 0.3 : 1.0
                color:   (!disabled && abHover.containsMouse)
                         ? (danger ? Qt.alpha(actionButton.theme.mError, 0.15) : actionButton.theme.mHover)
                         : "transparent"
                signal clicked()
                AtmoIcon {
                    anchors.centerIn: parent
                    icon:  iconName
                    color: (!parent.disabled && abHover.containsMouse) && parent.danger
                           ? actionButton.theme.mError
                           : (!parent.disabled && abHover.containsMouse)
                             ? actionButton.theme.mOnHover
                             : actionButton.theme.mOnSurface
                }
                MouseArea {
                    id:           abHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  parent.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
                    enabled:      !parent.disabled
                    onClicked:    parent.clicked()
                    onEntered:    root.pluginApi?.showTooltip?.(parent, actionButton.tip)
                    onExited:     root.pluginApi?.hideTooltip?.(parent)
                }
            }
            component SaveBtn: Rectangle {
                property var theme
                id: saveButton
                property string iconName:   ""
                property string labelText:  ""
                property string tip:        ""
                property bool   primary:    false
                height: 36
                radius: saveButton.theme.radiusS
                width:  _sbRow.implicitWidth + saveButton.theme.marginL
                color:  sbHover.containsMouse
                    ? (primary ? saveButton.theme.mPrimary : saveButton.theme.mSecondary || saveButton.theme.mPrimary)
                    : (primary ? Qt.tint(saveButton.theme.mSurfaceVariant, Qt.alpha(saveButton.theme.mPrimary, 0.16)) : saveButton.theme.mSurfaceVariant)
                opacity: overlayWin.isSaving ? 0.5 : 1.0
                signal clicked()
                Row {
                    id: _sbRow
                    anchors.centerIn: parent
                    spacing: saveButton.theme.marginXS
                    AtmoIcon { icon: iconName; color: sbHover.containsMouse ? saveButton.theme.mOnPrimary : (primary ? saveButton.theme.mPrimary : saveButton.theme.mOnSurface) }
                    NText { text: labelText; color: sbHover.containsMouse ? saveButton.theme.mOnPrimary : (primary ? saveButton.theme.mPrimary : saveButton.theme.mOnSurface); font.weight: Font.Bold; pointSize: saveButton.theme.fontSizeS }
                }
                MouseArea {
                    id: sbHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    enabled:      !overlayWin.isSaving
                    onClicked:  parent.clicked()
                    onEntered:  root.pluginApi?.showTooltip?.(parent, saveButton.tip)
                    onExited:   root.pluginApi?.hideTooltip?.(parent)
                }
            }
            property real _dragSx:  0; property real _dragSy:  0
            property real _dragStx: 0; property real _dragSty: 0
            component DragBtn: Rectangle {
                id: themeDragBtn
                property var theme
                property bool isVertical: false
                width:  30; height: 30
                radius: themeDragBtn.theme.radiusS
                color:  dragMA.containsMouse || dragMA.pressed ? themeDragBtn.theme.mHover : "transparent"
                Column {
                    anchors.centerIn: parent; spacing: themeDragBtn.theme.marginXS
                    visible: !parent.isVertical
                    Repeater {
                        model: 3
                        Rectangle { width: themeDragBtn.theme.marginL; height: themeDragBtn.theme.marginXXS; radius: themeDragBtn.theme.radiusXXXS; color: themeDragBtn.theme.mOnSurfaceVariant; opacity: 0.6 }
                    }
                }
                Row {
                    anchors.centerIn: parent; spacing: themeDragBtn.theme.marginXS
                    visible: parent.isVertical
                    Repeater {
                        model: 3
                        Rectangle { width: themeDragBtn.theme.marginXXS; height: themeDragBtn.theme.marginL; radius: themeDragBtn.theme.radiusXXXS; color: themeDragBtn.theme.mOnSurfaceVariant; opacity: 0.6 }
                    }
                }
                MouseArea {
                    id: dragMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.SizeAllCursor
                    onPressed: (mouse) => {
                        var gp = mapToItem(null, mouse.x, mouse.y)
                        toolbar._dragSx  = gp.x; toolbar._dragSy  = gp.y
                        toolbar._dragStx = overlayWin._tbUserX >= 0 ? overlayWin._tbUserX : toolbar.x
                        toolbar._dragSty = overlayWin._tbUserY >= 0 ? overlayWin._tbUserY : toolbar.y
                    }
                    onPositionChanged: (mouse) => {
                        if (!pressed) return
                        var gp = mapToItem(null, mouse.x, mouse.y)
                        overlayWin._tbUserX = toolbar._dragStx + (gp.x - toolbar._dragSx)
                        overlayWin._tbUserY = toolbar._dragSty + (gp.y - toolbar._dragSy)
                    }
                    onEntered: root.pluginApi?.showTooltip?.(parent, root.pluginApi?.tr("annotate.dragToolbar"))
                    onExited:  root.pluginApi?.hideTooltip?.(parent)
                }
            }
            readonly property var toolDefs: [
                { id: "pencil",      icon: "pencil",         tooltip: root.mainInstance?.pluginApi?.tr("annotate.toolPencil")      },
                { id: "highlighter", icon: "highlight",      tooltip: root.mainInstance?.pluginApi?.tr("annotate.toolHighlighter") },
                { id: "line",        icon: "slash",          tooltip: root.mainInstance?.pluginApi?.tr("annotate.toolLine")        },
                { id: "arrow",       icon: "arrow-up-right", tooltip: root.mainInstance?.pluginApi?.tr("annotate.toolArrow")       },
                { id: "rect",        icon: "square",         tooltip: root.mainInstance?.pluginApi?.tr("annotate.toolRect")        },
                { id: "circle",      icon: "circle",         tooltip: root.mainInstance?.pluginApi?.tr("annotate.toolCircle")      },
                { id: "text",        icon: "text-size",      tooltip: root.mainInstance?.pluginApi?.tr("annotate.toolText")        },
                { id: "blur",        icon: "eye-off",        tooltip: root.mainInstance?.pluginApi?.tr("annotate.toolBlur")        },
                { id: "step",        icon: "number-123",     tooltip: root.mainInstance?.pluginApi?.tr("annotate.toolStep")        },
                { id: "ruler",       icon: "ruler-2",        tooltip: root.mainInstance?.pluginApi?.tr("annotate.toolRuler")       }
            ]
            readonly property var colorDefs: [
                "#FF4444", "#FF8C00", "#FFD700", "#44FF88",
                "#44AAFF", "#CC44FF", "#FF44CC", "#FFFFFF", "#000000"
            ]
            readonly property var sizeDefs: [
                { size: 2, label: root.mainInstance?.pluginApi?.tr("annotate.sizeS") },
                { size: 4, label: root.mainInstance?.pluginApi?.tr("annotate.sizeM") },
                { size: 7, label: root.mainInstance?.pluginApi?.tr("annotate.sizeL") }
            ]
            function _reindexSteps(strokes) {
                var result = []
                var n = 1
                for (var i = 0; i < strokes.length; i++) {
                    if (strokes[i].type === "step") {
                        result.push({ type: "step", color: strokes[i].color, size: strokes[i].size,
                                      x1: strokes[i].x1, y1: strokes[i].y1, step: n++ })
                    } else {
                        result.push(strokes[i])
                    }
                }
                return result
            }
            function doUndo() {
                if (overlayWin.strokes.length > 0) {
                    var popped = overlayWin.strokes[overlayWin.strokes.length - 1]
                    var arr    = _reindexSteps(overlayWin.strokes.slice(0, -1))
                    var count  = 1
                    for (var i = 0; i < arr.length; i++)
                        if (arr[i].type === "step") count++
                    overlayWin.strokes     = arr
                    overlayWin.stepCounter = count
                    var rs = overlayWin._redoStack.slice()
                    rs.push(popped)
                    overlayWin._redoStack = rs
                    overlayWin._invalidateCache()
                    drawCanvas.requestPaint()
                }
            }
            function doRedo() {
                if (overlayWin._redoStack.length > 0) {
                    var rs     = overlayWin._redoStack.slice()
                    var stroke = rs.pop()
                    overlayWin._redoStack = rs
                    var arr = overlayWin.strokes.slice()
                    arr.push(stroke)
                    overlayWin.strokes = _reindexSteps(arr)
                    var count = 1
                    for (var i = 0; i < overlayWin.strokes.length; i++)
                        if (overlayWin.strokes[i].type === "step") count++
                    overlayWin.stepCounter = count
                    overlayWin._invalidateCache()
                    drawCanvas.requestPaint()
                }
            }
            function doClear() {
                overlayWin.strokes     = []
                overlayWin._redoStack  = []
                overlayWin.stepCounter = 1
                overlayWin._invalidateCache()
                drawCanvas.requestPaint()
            }
            function doClose() {
                overlayWin.strokes     = []
                overlayWin._redoStack  = []
                overlayWin.stepCounter = 1
                overlayWin._invalidateCache()
                root.hide()
            }
            Loader {
                id: toolbarContent
                anchors.centerIn: parent
                sourceComponent: toolbar.useVertical ? colLayout : rowLayout
            }
            Component {
                id: rowLayout
                Row {
                    spacing: root.theme.marginXS
                    Repeater {
                        model: toolbar.toolDefs
                        ToolBtn {
                          theme: root.theme
                          toolId: modelData.id; iconName: modelData.icon; tip: modelData.tooltip }
                    }
                    ToolbarSeparator {
                      theme: root.theme
                    }
                    ZoomBtn {
                        theme: root.theme
                        iconName:   "zoom-out"
                        tip:        root.mainInstance?.pluginApi?.tr("annotate.zoomOut")
                        btnEnabled: root.zoomScale > 1.0
                        onClicked:  overlayWin.requestZoom(Math.max(1.0, root.zoomScale - 1.0))
                    }
                    NText {
                        anchors.verticalCenter: parent.verticalCenter
                        text:                   root.zoomScale === 1.0 ? "1×" : Math.round(root.zoomScale) + "×"
                        color:                  root.zoomScale > 1.0 ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
                        pointSize:              root.theme.fontSizeXS
                        font.bold:              root.zoomScale > 1.0
                        width:                  22
                        horizontalAlignment:    Text.AlignHCenter
                    }
                    ZoomBtn {
                        theme: root.theme
                        iconName:   "zoom-in"
                        tip:        root.mainInstance?.pluginApi?.tr("annotate.zoomIn")
                        btnEnabled: root.zoomScale < 5.0
                        onClicked:  overlayWin.requestZoom(Math.min(5.0, root.zoomScale + 1.0))
                    }
                    ToolbarSeparator {
                      theme: root.theme
                    }
                    Rectangle {
                        width:  root.theme.marginXL; height: root.theme.marginXL
                        radius: Math.round(root.theme.marginXL / 2)
                        anchors.verticalCenter: parent.verticalCenter
                        color:        overlayWin.drawColor
                        border.color: overlayWin.showPopover ? root.theme.mPrimary : Qt.rgba(0, 0, 0, 0.2)
                        border.width: overlayWin.showPopover ? root.theme.borderM : root.theme.borderS
                        scale: colorBtnH.containsMouse ? 1.1 : 1
                        Behavior on scale { NumberAnimation { duration: 80 } }
                        MouseArea {
                            id: colorBtnH
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: overlayWin.showPopover = !overlayWin.showPopover
                            onEntered: root.pluginApi?.showTooltip?.(parent, root.pluginApi?.tr("annotate.colorSize"))
                            onExited:  root.pluginApi?.hideTooltip?.(parent)
                        }
                    }
                    ToolbarSeparator {
                      theme: root.theme
                    }
                    ActionBtn {
                        theme: root.theme
                        iconName:  "corner-up-left"
                        tip:       root.mainInstance?.pluginApi?.tr("annotate.undo")
                        disabled:  overlayWin.strokes.length === 0
                        onClicked: toolbar.doUndo()
                    }
                    ActionBtn {
                        theme: root.theme
                        iconName:  "corner-up-right"
                        tip:       root.mainInstance?.pluginApi?.tr("annotate.redo")
                        disabled:  overlayWin._redoStack.length === 0
                        onClicked: toolbar.doRedo()
                    }
                    ActionBtn {
                        theme: root.theme
                        iconName:  "trash"
                        tip:       root.mainInstance?.pluginApi?.tr("annotate.clearAll")
                        danger:    true
                        onClicked: toolbar.doClear()
                    }
                    SaveBtn {
                        theme: root.theme
                        iconName:  "copy"
                        labelText: overlayWin.isSaving
                            ? root.mainInstance?.pluginApi?.tr("annotate.copying")
                            : root.mainInstance?.pluginApi?.tr("annotate.copy")
                        tip:     root.mainInstance?.pluginApi?.tr("annotate.copyTip")
                        primary: true
                        onClicked: overlayWin.flattenAndCopy()
                    }
                    SaveBtn {
                        theme: root.theme
                        iconName:  "device-floppy"
                        labelText: overlayWin.isSaving
                            ? root.mainInstance?.pluginApi?.tr("annotate.saving")
                            : root.mainInstance?.pluginApi?.tr("annotate.save")
                        tip:     root.mainInstance?.pluginApi?.tr("annotate.saveTip")
                        primary: false
                        onClicked: overlayWin.flattenAndSave()
                    }
                    ActionBtn {
                        theme: root.theme
                        iconName:  "share"
                        tip:       root.mainInstance?.pluginApi?.tr("annotate.shareTip")
                        disabled:  overlayWin.isUploading
                        onClicked: overlayWin.flattenAndShare()
                    }
                    ActionBtn {
                        theme: root.theme
                        iconName:  "refresh"
                        tip:       root.mainInstance?.pluginApi?.tr("annotate.refresh")
                    onClicked: { const api = root.actionPolicy?.api; root.hide(); root.mainInstance?.runAnnotate(api) }
                    }
                    ActionBtn {
                        theme: root.theme
                        iconName:  "x"
                        tip:       root.mainInstance?.pluginApi?.tr("annotate.close")
                        onClicked: toolbar.doClose()
                    }
                    ToolbarSeparator {
                      theme: root.theme
                    }
                    DragBtn {
                      theme: root.theme
                      isVertical: false; anchors.verticalCenter: parent.verticalCenter }
                }
            }
            Component {
                id: colLayout
                Column {
                    spacing: root.theme.marginXS
                    Repeater {
                        model: toolbar.toolDefs
                        ToolBtn {
                          theme: root.theme
                          toolId: modelData.id; iconName: modelData.icon; tip: modelData.tooltip }
                    }
                    ToolbarSeparator {
                      theme: root.theme
                    }
                    ZoomBtn {
                        theme: root.theme
                        iconName:   "zoom-out"
                        tip:        root.mainInstance?.pluginApi?.tr("annotate.zoomOut")
                        btnEnabled: root.zoomScale > 1.0
                        onClicked:  overlayWin.requestZoom(Math.max(1.0, root.zoomScale - 1.0))
                    }
                    NText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text:      root.zoomScale === 1.0 ? "1×" : Math.round(root.zoomScale) + "×"
                        color:     root.zoomScale > 1.0 ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
                        pointSize: root.theme.fontSizeXS
                        font.bold: root.zoomScale > 1.0
                    }
                    ZoomBtn {
                        theme: root.theme
                        iconName:   "zoom-in"
                        tip:        root.mainInstance?.pluginApi?.tr("annotate.zoomIn")
                        btnEnabled: root.zoomScale < 5.0
                        onClicked:  overlayWin.requestZoom(Math.min(5.0, root.zoomScale + 1.0))
                    }
                    ToolbarSeparator {
                      theme: root.theme
                    }
                    Rectangle {
                        width:  root.theme.marginXL; height: root.theme.marginXL
                        radius: Math.round(root.theme.marginXL / 2)
                        anchors.horizontalCenter: parent.horizontalCenter
                        color:        overlayWin.drawColor
                        border.color: overlayWin.showPopover ? root.theme.mPrimary : Qt.rgba(0, 0, 0, 0.2)
                        border.width: overlayWin.showPopover ? root.theme.borderM : root.theme.borderS
                        scale: colorBtnV.containsMouse ? 1.1 : 1
                        Behavior on scale { NumberAnimation { duration: 80 } }
                        MouseArea {
                            id: colorBtnV
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: overlayWin.showPopover = !overlayWin.showPopover
                            onEntered: root.pluginApi?.showTooltip?.(parent, root.pluginApi?.tr("annotate.colorSize"))
                            onExited:  root.pluginApi?.hideTooltip?.(parent)
                        }
                    }
                    ToolbarSeparator {
                      theme: root.theme
                    }
                    ActionBtn {
                        theme: root.theme
                        iconName:  "corner-up-left"
                        tip:       root.mainInstance?.pluginApi?.tr("annotate.undo")
                        disabled:  overlayWin.strokes.length === 0
                        onClicked: toolbar.doUndo()
                    }
                    ActionBtn {
                        theme: root.theme
                        iconName:  "corner-up-right"
                        tip:       root.mainInstance?.pluginApi?.tr("annotate.redo")
                        disabled:  overlayWin._redoStack.length === 0
                        onClicked: toolbar.doRedo()
                    }
                    ActionBtn {
                        theme: root.theme
                        iconName:  "trash"
                        tip:       root.mainInstance?.pluginApi?.tr("annotate.clearAll")
                        danger:    true
                        onClicked: toolbar.doClear()
                    }
                    ActionBtn {
                        theme: root.theme
                        iconName:  "copy"
                        tip:       root.mainInstance?.pluginApi?.tr("annotate.copyTip")
                        onClicked: overlayWin.flattenAndCopy()
                    }
                    ActionBtn {
                        theme: root.theme
                        iconName:  "device-floppy"
                        tip:       root.mainInstance?.pluginApi?.tr("annotate.saveTip")
                        onClicked: overlayWin.flattenAndSave()
                    }
                    ActionBtn {
                        theme: root.theme
                        iconName:  "share"
                        tip:       root.mainInstance?.pluginApi?.tr("annotate.shareTip")
                        disabled:  overlayWin.isUploading
                        onClicked: overlayWin.flattenAndShare()
                    }
                    ActionBtn {
                        theme: root.theme
                        iconName:  "refresh"
                        tip:       root.mainInstance?.pluginApi?.tr("annotate.refresh")
                        onClicked: { const api = root.actionPolicy?.api; root.hide(); root.mainInstance?.runAnnotate(api) }
                    }
                    ActionBtn {
                        theme: root.theme
                        iconName:  "x"
                        tip:       root.mainInstance?.pluginApi?.tr("annotate.close")
                        onClicked: toolbar.doClose()
                    }
                    ToolbarSeparator {
                      theme: root.theme
                    }
                    DragBtn {
                      theme: root.theme
                      isVertical: true; anchors.horizontalCenter: parent.horizontalCenter }
                }
            }
        }
        Rectangle {
			id: popover
			visible: overlayWin.isPrimary && overlayWin.showPopover
			radius: root.theme.radiusL
			color: root.theme.mSurface
			border.color: root.theme.capsuleBorderColor
			border.width: root.theme.capsuleBorderWidth
			width: toolbar.useVertical
				? (popContent.implicitWidth + root.theme.marginS)
				: (popContent.implicitWidth + root.theme.marginM)
			height: toolbar.useVertical
				? (popContent.implicitHeight + root.theme.marginM)
				: (popContent.implicitHeight + root.theme.marginS)
			readonly property bool _canGoRight: toolbar.x + toolbar.width + width + root.theme.marginXS <= overlayWin.width
			x: toolbar.useVertical
				? (_canGoRight
					? toolbar.x + toolbar.width + root.theme.marginXS
					: Math.max(root.theme.marginS, toolbar.x - width - root.theme.marginXS))
				: Math.max(root.theme.marginS, Math.min(
					toolbar.x + (toolbar.width - width) / 2,
					overlayWin.width - width - root.theme.marginS
				))
			y: toolbar.useVertical
				? Math.max(root.theme.marginS, Math.min(
					toolbar.y + (toolbar.height - height) / 2,
					overlayWin.height - height - root.theme.marginS
				))
				: (toolbar.y >= height + root.theme.marginS
					? toolbar.y - height - root.theme.marginXS
					: toolbar.y + toolbar.height + root.theme.marginXS)
            Loader {
                id: popContent
                anchors.centerIn: parent
                sourceComponent: toolbar.useVertical ? popColComp : popRowComp
            }
            Component {
                id: popRowComp
                Row {
                    spacing: root.theme.marginS
                    Repeater {
                        model: toolbar.colorDefs
                        delegate: Rectangle {
                            id: colorSwatchH
                            required property string modelData
                            width: 20; height: 20; radius: 10; color: modelData
                            border.color: overlayWin.drawColor.toString().toUpperCase() === modelData.toUpperCase() ? root.theme.mPrimary : Qt.rgba(0, 0, 0, 0.15)
                            border.width: overlayWin.drawColor.toString().toUpperCase() === modelData.toUpperCase() ? root.theme.borderM : root.theme.borderS
                            scale: chH.containsMouse ? 1.2 : 1
                            Behavior on scale { NumberAnimation { duration: 80 } }
                            MouseArea {
                                id: chH
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { overlayWin.drawColor = colorSwatchH.modelData; overlayWin.showPopover = false }
                            }
                        }
                    }
                    Rectangle { width: root.theme.borderS; height: 16; color: root.theme.mOnSurfaceVariant; opacity: 0.3; anchors.verticalCenter: parent.verticalCenter }
                    Repeater {
                        model: toolbar.sizeDefs
                        delegate: Rectangle {
                            id: sizeButtonH
                            required property var modelData
                            width: 28; height: 24; radius: root.theme.radiusS
                            color: overlayWin.drawSize === modelData.size ? Qt.tint(root.theme.mSurfaceVariant, Qt.alpha(root.theme.mPrimary, 0.16)) : (shH.containsMouse ? root.theme.mHover : "transparent")
                            border.color: overlayWin.drawSize === modelData.size ? root.theme.mPrimary : "transparent"
                            border.width: root.theme.borderS
                            Row {
                                anchors.centerIn: parent; spacing: root.theme.marginXS
                                Rectangle { width: sizeButtonH.modelData.size * 2; height: sizeButtonH.modelData.size * 2; radius: sizeButtonH.modelData.size; color: overlayWin.drawColor; anchors.verticalCenter: parent.verticalCenter }
                                NText { text: sizeButtonH.modelData.label; pointSize: root.theme.fontSizeXS; color: root.theme.mOnSurfaceVariant; anchors.verticalCenter: parent.verticalCenter }
                            }
                            MouseArea {
                                id: shH
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { overlayWin.drawSize = sizeButtonH.modelData.size; overlayWin.showPopover = false }
                            }
                        }
                    }
                }
            }
            Component {
                id: popColComp
                Column {
                    spacing: root.theme.marginXS
                    Repeater {
                        model: toolbar.colorDefs
                        delegate: Item {
                            id: colorSwatchV
                            required property string modelData
                            width: 32; height: 20
                            Rectangle {
                                width:  root.theme.marginXL + root.theme.marginXXS
                                height: root.theme.marginXL + root.theme.marginXXS
                                radius: Math.round((root.theme.marginXL + root.theme.marginXXS) / 2)
                                anchors.centerIn: parent
                                color:        colorSwatchV.modelData
                                border.color: overlayWin.drawColor.toString().toUpperCase() === colorSwatchV.modelData.toUpperCase() ? root.theme.mPrimary : Qt.rgba(0, 0, 0, 0.15)
                                border.width: overlayWin.drawColor.toString().toUpperCase() === colorSwatchV.modelData.toUpperCase() ? root.theme.borderM : root.theme.borderS
                                scale: chV.containsMouse ? 1.2 : 1
                                Behavior on scale { NumberAnimation { duration: 80 } }
                                MouseArea {
                                    id: chV
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { overlayWin.drawColor = colorSwatchV.modelData; overlayWin.showPopover = false }
                                }
                            }
                        }
                    }
                    Rectangle { width: 16; height: root.theme.borderS; color: root.theme.mOnSurfaceVariant; opacity: 0.3; anchors.horizontalCenter: parent.horizontalCenter }
                    Repeater {
                        model: toolbar.sizeDefs
                        delegate: Rectangle {
                            id: sizeButtonV
                            required property var modelData
                            width: 32; height: 24; radius: root.theme.radiusS
                            color: overlayWin.drawSize === modelData.size ? Qt.tint(root.theme.mSurfaceVariant, Qt.alpha(root.theme.mPrimary, 0.16)) : (shV.containsMouse ? root.theme.mHover : "transparent")
                            border.color: overlayWin.drawSize === modelData.size ? root.theme.mPrimary : "transparent"
                            border.width: root.theme.borderS
                            Row {
                                anchors.centerIn: parent; spacing: root.theme.marginXS
                                Rectangle { width: sizeButtonV.modelData.size * 2; height: sizeButtonV.modelData.size * 2; radius: sizeButtonV.modelData.size; color: overlayWin.drawColor; anchors.verticalCenter: parent.verticalCenter }
                                NText { text: sizeButtonV.modelData.label; pointSize: root.theme.fontSizeXS; color: root.theme.mOnSurfaceVariant; anchors.verticalCenter: parent.verticalCenter }
                            }
                            MouseArea {
                                id: shV
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { overlayWin.drawSize = sizeButtonV.modelData.size; overlayWin.showPopover = false }
                            }
                        }
                    }
                }
            }
        }
        function shareCurrent(session, policy) {
            return session === root._session && root.isVisible && policy === root.actionPolicy && policy?.context.current()
        }
        function _doUpload(file, policy, session) {
            if (!shareCurrent(session, policy)) { overlayWin.isUploading = false; return false }
            var apiKey     = (policy.settings.x02ApiKey ?? "").trim()
            var expiry     = (policy.settings.x02Expiry ?? "7d").trim()
            var scriptPath = Qt.resolvedUrl("../scripts/share-upload.sh").toString().replace("file://", "")
            uploadProc.actionPolicy = policy
            uploadProc.session = session
            uploadProc.exec({ command: ["bash", scriptPath, file, apiKey, expiry] })
        }
        function flattenAndShare() {
            if (!canReadBackground()) return
            const policy = root.actionPolicy
            const session = root._session
            var skipPop = policy.settings.shareSkipPopover ?? false
            overlayWin.isUploading      = true
            overlayWin.shareUrl         = ""
            overlayWin.uploadFailed     = false
            overlayWin.showSharePopover = !skipPop
            if (root.zoomScale > 1.0) {
                _doUpload(root.imagePath, policy, session)
            } else {
                const grabbed = drawCanvas.grabToImage(function(result) {
                    if (!shareCurrent(session, policy)) { overlayWin.isUploading = false; return }
                    if (!result || !result.saveToFile(TempPaths.path("screen-toolkit-overlay.png"))) {
                        overlayWin.isUploading  = false
                        overlayWin.uploadFailed = true
                        return
                    }
                    flattenForShareProc.actionPolicy = policy
                    flattenForShareProc.session = session
                    flattenForShareProc.exec({ command: [
                        "bash", overlayWin._annotateScript, "share-flatten",
                        root.backgroundPath,
                        TempPaths.path("screen-toolkit-overlay.png")
                    ]})
                })
                if (!grabbed) overlayWin.isUploading = false
            }
        }
        function flattenAndSave() {
            if (!canReadBackground()) return
            const policy = root.actionPolicy
            if (!policy?.context.current()) return false
            overlayWin.isSaving = true
            var home     = Quickshell.env("HOME") || ""
            var settings = policy.settings
            saveFileProc.actionPolicy = policy
            const session = root._session
            saveFileProc.session = session
            var filename = U.buildFilename("annotate", ".png", settings?.filenameFormat)
            var custom   = root._annotateOutputDir()
            if (root.zoomScale > 1.0) {
                if (custom === "__auto__") {
                    saveFileProc.exec({ command: [
                        "bash", overlayWin._annotateScript, "save-auto",
                        root.imagePath, filename,
                        home + "/Pictures/Screenshots",
                        home + "/Pictures"
                    ]})
                } else {
                    saveFileProc.exec({ command: [
                        "bash", overlayWin._annotateScript, "save",
                        root.imagePath, custom + "/" + filename
                    ]})
                }
            } else {
                const grabbed = drawCanvas.grabToImage(function(result) {
                    if (!policy.context.current()) { overlayWin.isSaving = false; return }
                    if (!result || !result.saveToFile(TempPaths.path("screen-toolkit-overlay.png"))) {
                        overlayWin.isSaving = false
                        Feedback.showCompletion(root.pluginApi, fullMask, overlayWin.shareCurrent(session, policy) && overlayWin.isPrimary, { kind: "error", title: root.pluginApi?.tr("annotate.saveFileFailed") })
                        return
                    }
                    if (custom === "__auto__") {
                        saveFileProc.exec({ command: [
                            "bash", overlayWin._annotateScript, "save-overlay-auto",
                            root.backgroundPath,
                            TempPaths.path("screen-toolkit-overlay.png"),
                            filename,
                            home + "/Pictures/Screenshots",
                            home + "/Pictures"
                        ]})
                    } else {
                        saveFileProc.exec({ command: [
                            "bash", overlayWin._annotateScript, "save-overlay",
                            root.backgroundPath,
                            TempPaths.path("screen-toolkit-overlay.png"),
                            custom + "/" + filename
                        ]})
                    }
                })
                if (!grabbed) overlayWin.isSaving = false
            }
        }
        function flattenAndCopy() {
            if (!canReadBackground()) return
            const policy = root.actionPolicy
            if (!policy?.context.current()) return false
            copyProc.actionPolicy = policy
            clipFlattenProc.actionPolicy = policy
            const session = root._session
            copyProc.session = session
            clipFlattenProc.session = session
            overlayWin.isSaving = true
            if (root.zoomScale > 1.0) {
                copyProc.exec({ command: [
                    "bash", overlayWin._annotateScript, "copy-zoom", root.imagePath
                ]})
            } else {
                const grabbed = drawCanvas.grabToImage(function(result) {
                    if (!policy.context.current()) { overlayWin.isSaving = false; return }
                    if (!result || !result.saveToFile(TempPaths.path("screen-toolkit-overlay.png"))) {
                        overlayWin.isSaving = false
                        Feedback.showCompletion(root.pluginApi, fullMask, overlayWin.shareCurrent(session, policy) && overlayWin.isPrimary, { kind: "error", title: root.pluginApi?.tr("annotate.copyFailed") })
                        return
                    }
                    clipFlattenProc.exec({ command: [
                        "bash", overlayWin._annotateScript, "copy",
                        root.backgroundPath,
                        TempPaths.path("screen-toolkit-overlay.png")
                    ]})
                })
                if (!grabbed) overlayWin.isSaving = false
            }
        }
    }
}
