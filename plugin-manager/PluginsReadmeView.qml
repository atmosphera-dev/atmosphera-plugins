pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import qs.Commons
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  property string selectedPluginId: ""

  property var _readmeBlocks: []
  property bool _readmeLoading: false
  property string _readmeBuffer: ""
  property bool _parseFailed: false

  property string fallbackReadmeUrl: ""
  property string _readmeBaseUrl: ""

  readonly property string _mdScriptPath: pluginApi ? pluginApi.pluginDir + "/scripts/md-to-blocks.py" : ""
  readonly property string _tmpFile: "/tmp/noctalia-pm-readme-" + Date.now() + "-" + Math.floor(Math.random() * 100000) + ".md"

  // Validate plugin ID — only allow safe characters (alphanumeric, hyphens, underscores)
  function _isValidPluginId(pluginId) {
    return (/^[a-zA-Z0-9_-]+$/).test(pluginId)
  }

  // Only open http/https URLs
  function _safeOpenUrl(link) {
    if (link.indexOf("http://") === 0 || link.indexOf("https://") === 0) {
      Qt.openUrlExternally(link)
    }
  }

  onSelectedPluginIdChanged: {
    if (selectedPluginId) {
      _loadReadme(selectedPluginId)
    } else {
      _readmeBlocks = []
      _readmeLoading = false
      _parseFailed = false
    }
  }

  // Step 1: Parse local README via Python script
  Process {
    id: readmeProcess
    stdout: SplitParser {
      onRead: data => { root._readmeBuffer += data + "\n" }
    }
    onExited: exitCode => {
      if (exitCode === 0 && root._readmeBuffer.trim() !== "") {
        root._readmeBaseUrl = "file://" + PluginRegistry.pluginsDir + "/" + root.selectedPluginId + "/"
        root._applyBlocks(root._readmeBuffer)
      } else if (root.fallbackReadmeUrl !== "") {
        root._readmeBuffer = ""
        curlProcess.command = ["curl", "-s", "--max-time", "10", "--fail", "--proto", "=https", "-o", root._tmpFile, root.fallbackReadmeUrl]
        curlProcess.running = true
      } else {
        root._readmeBaseUrl = ""
        root._readmeBlocks = []
        root._readmeBuffer = ""
        root._readmeLoading = false
      }
    }
  }

  // Step 1b: Download remote README
  Process {
    id: curlProcess
    onExited: exitCode => {
      if (exitCode === 0) {
        var url = root.fallbackReadmeUrl
        root._readmeBaseUrl = url.substring(0, url.lastIndexOf("/") + 1)
        root._readmeBuffer = ""
        convertRemoteProcess.command = ["python3", root._mdScriptPath, root._tmpFile]
        convertRemoteProcess.running = true
      } else {
        root._cleanupTmpFile()
        root._readmeBaseUrl = ""
        root._readmeBlocks = []
        root._readmeBuffer = ""
        root._readmeLoading = false
      }
    }
  }

  // Step 2b: Parse remote README
  Process {
    id: convertRemoteProcess
    stdout: SplitParser {
      onRead: data => { root._readmeBuffer += data + "\n" }
    }
    onExited: exitCode => {
      root._cleanupTmpFile()
      if (exitCode === 0 && root._readmeBuffer.trim() !== "") {
        root._applyBlocks(root._readmeBuffer)
      } else {
        root._readmeBlocks = []
        root._readmeBuffer = ""
        root._readmeLoading = false
      }
    }
  }

  function _applyBlocks(buffer) {
    try {
      var parsed = JSON.parse(buffer.trim())
      if (parsed.length === 1 && parsed[0].type === "raw") {
        root._parseFailed = true
        root._readmeBlocks = parsed
      } else {
        root._parseFailed = false
        root._readmeBlocks = parsed
      }
    } catch (e) {
      root._parseFailed = true
      root._readmeBlocks = [{"type": "raw", "text": buffer}]
    }
    root._readmeBuffer = ""
    root._readmeLoading = false
  }

  function _loadReadme(pluginId) {
    if (readmeProcess.running) readmeProcess.running = false
    if (curlProcess.running) curlProcess.running = false
    if (convertRemoteProcess.running) convertRemoteProcess.running = false
    _readmeLoading = true
    _readmeBlocks = []
    _readmeBuffer = ""
    _parseFailed = false

    if (!root._isValidPluginId(pluginId)) {
      _readmeLoading = false
      return
    }

    if (!root._mdScriptPath) {
      Logger.w("PluginManager", "Script path not available yet")
      _readmeLoading = false
      return
    }

    var localPath = PluginRegistry.pluginsDir + "/" + pluginId + "/README.md"
    readmeProcess.command = ["python3", root._mdScriptPath, localPath]
    readmeProcess.running = true
  }

  // Cleanup temp file
  Process {
    id: cleanupProcess
  }

  function _cleanupTmpFile() {
    cleanupProcess.command = ["rm", "-f", root._tmpFile]
    cleanupProcess.running = true
  }

  Component.onDestruction: {
    if (readmeProcess.running) readmeProcess.running = false
    if (curlProcess.running) curlProcess.running = false
    if (convertRemoteProcess.running) convertRemoteProcess.running = false
    _cleanupTmpFile()
  }

  // Escape HTML entities to prevent injection
  function _escapeHtml(text) {
    if (!text) return ""
    return text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;')
  }

  // Format inline markup: **bold**, *italic*, ~~strike~~, `code`, links, softbreaks
  function _formatInline(text) {
    if (!text) return ""
    if (text.length > 10000) return _escapeHtml(text)
    var result = _escapeHtml(text)
    // Strikethrough: ~~text~~ → <s>text</s>  (before bold so ** isn't touched)
    result = result.replace(/~~([^~]+)~~/g, '<s>$1</s>')
    // Bold: **text** → <b>text</b>  (before italic so ** doesn't get eaten as *..*)
    result = result.replace(/\*\*([^*]+)\*\*/g, '<b>$1</b>')
    // Italic: *text* → <i>text</i>  (non-greedy, no leading space to avoid stray asterisks)
    result = result.replace(/\*([^*\s][^*]*?)\*/g, '<i>$1</i>')
    // Inline code: `code` → styled span
    result = result.replace(/`([^`]+)`/g,
      '<code style="font-family:monospace;background-color:' + root.theme.mSurfaceVariant + ';color:' + root.theme.mOnSurfaceVariant + ';">$1</code>')
    // Links: [text](url) → clickable (http/https only)
    result = result.replace(/\[([^\]]+)\]\((https?:\/\/[^)]+)\)/g,
      '<a href="$2" style="color:' + root.theme.mPrimary + ';">$1</a>')
    // Softbreaks / hardbreaks: preserve line breaks from the markdown source
    result = result.replace(/\n/g, '<br/>')
    return result
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: root.theme.marginM

    // Header
    RowLayout {
      Layout.fillWidth: true
      spacing: root.theme.marginM
      visible: root.selectedPluginId !== ""

      NText {
        text: {
          var m = PluginRegistry.getPluginManifest(root.selectedPluginId)
          return m ? (m.name || root.selectedPluginId) : root.selectedPluginId
        }
        pointSize: root.theme.fontSizeL
        font.weight: root.theme.fontWeightSemiBold
        color: root.theme.mOnSurface
        elide: Text.ElideRight
        Layout.fillWidth: true
      }

      NText {
        text: {
          var m = PluginRegistry.getPluginManifest(root.selectedPluginId)
          return m && m.version ? pluginApi?.tr("panel.version-prefix") + m.version : ""
        }
        pointSize: root.theme.fontSizeM
        color: root.theme.mOnSurfaceVariant
      }
    }

    NDivider {
      Layout.fillWidth: true
      visible: root.selectedPluginId !== ""
    }

    NScrollView {
      Layout.fillWidth: true
      Layout.fillHeight: true
      horizontalPolicy: ScrollBar.AlwaysOff
      gradientColor: root.theme.mSurface
      leftPadding: root.theme.marginL

      ColumnLayout {
        width: parent.width
        spacing: 0

        // No plugin selected
        Item {
          visible: root.selectedPluginId === ""
          Layout.fillWidth: true
          Layout.preferredHeight: Math.round(120 * root.theme.uiScaleRatio)
          NText {
            anchors.centerIn: parent
            text: pluginApi?.tr("panel.readme-select-plugin")
            color: root.theme.mOnSurfaceVariant
            pointSize: root.theme.fontSizeM
          }
        }

        // Loading
        Item {
          visible: root._readmeLoading
          Layout.fillWidth: true
          Layout.preferredHeight: Math.round(120 * root.theme.uiScaleRatio)
          NBusyIndicator {
            anchors.centerIn: parent
            running: root._readmeLoading
          }
        }

        // No README
        Item {
          visible: !root._readmeLoading && root.selectedPluginId !== "" && root._readmeBlocks.length === 0
          Layout.fillWidth: true
          Layout.preferredHeight: Math.round(120 * root.theme.uiScaleRatio)
          NText {
            anchors.centerIn: parent
            text: pluginApi?.tr("panel.readme-not-available")
            color: root.theme.mOnSurfaceVariant
            pointSize: root.theme.fontSizeM
          }
        }

        // Fallback: raw markdown (when markdown-it-py not available)
        // README images (relative ones against the plugin folder) through
        // the shared image owner.
        NImageText {
          tooltipApi: root.pluginApi
          visible: root._parseFailed && root._readmeBlocks.length > 0
          width: parent.width
          text: root._readmeBlocks.length > 0 && root._readmeBlocks[0].type === "raw" ? root._readmeBlocks[0].text : ""
          format: "markdown"
          baseUrl: root._readmeBaseUrl
          wrapMode: Text.WordWrap
          color: root.theme.mOnSurface
          pointSize: root.theme.fontSizeM
        }

        // Block renderer
        Repeater {
          model: root._parseFailed ? [] : root._readmeBlocks

          delegate: Loader {
            id: blockLoader
            required property var modelData
            Layout.fillWidth: true
            Layout.topMargin: {
              if (!modelData) return 0
              if (modelData.type === "heading") return root.theme.marginL
              if (modelData.type === "hr") return root.theme.marginL
              return root.theme.marginS
            }
            Layout.bottomMargin: {
              if (!modelData) return 0
              if (modelData.type === "heading") return root.theme.marginS
              return 0
            }

            sourceComponent: {
              if (!modelData) return null
              switch (modelData.type) {
                case "heading": return headingComponent
                case "paragraph": return paragraphComponent
                case "code": return codeComponent
                case "list": return listComponent
                case "image": return imageComponent
                case "blockquote": return blockquoteComponent
                case "table": return tableComponent
                case "hr": return hrComponent
                default: return paragraphComponent
              }
            }

            property var blockData: modelData

            // ── Block Components ──

            Component {
              id: headingComponent
              NImageText {
                tooltipApi: root.pluginApi
                width: parent ? parent.width : 0
                text: root._formatInline(blockLoader.blockData ? blockLoader.blockData.text : "")
                format: "rich"
                wrapMode: Text.WordWrap
                color: root.theme.mOnSurface
                fontWeight: root.theme.fontWeightBold
                pointSize: {
                  if (!blockLoader.blockData) return root.theme.fontSizeM
                  switch (blockLoader.blockData.level) {
                    case 1: return root.theme.fontSizeXXL
                    case 2: return root.theme.fontSizeXL
                    case 3: return root.theme.fontSizeL
                    default: return root.theme.fontSizeM
                  }
                }
                onLinkActivated: link => root._safeOpenUrl(link)
              }
            }

            Component {
              id: paragraphComponent
              NImageText {
                tooltipApi: root.pluginApi
                width: parent ? parent.width : 0
                text: root._formatInline(blockLoader.blockData ? blockLoader.blockData.text : "")
                format: "rich"
                wrapMode: Text.WordWrap
                color: root.theme.mOnSurface
                pointSize: root.theme.fontSizeM
                onLinkActivated: link => root._safeOpenUrl(link)
              }
            }

            Component {
              id: codeComponent
              Rectangle {
                width: parent ? parent.width : 0
                implicitHeight: codeText.implicitHeight + root.theme.margin2L
                radius: root.theme.radiusS
                color: root.theme.mSurfaceVariant
                border.color: root.theme.boxBorderColor
                border.width: root.theme.borderS

                NText {
                  id: codeText
                  anchors.fill: parent
                  anchors.margins: root.theme.marginL
                  text: blockLoader.blockData ? blockLoader.blockData.text : ""
                  family: Settings.data.ui.fontFixed
                  wrapMode: Text.WordWrap
                  elide: Text.ElideNone
                  color: root.theme.mOnSurfaceVariant
                  pointSize: root.theme.fontSizeS
                }
              }
            }

            Component {
              id: listComponent
              ColumnLayout {
                width: parent ? parent.width : 0
                spacing: root.theme.marginXS

                Repeater {
                  model: blockLoader.blockData ? blockLoader.blockData.items : []

                  delegate: RowLayout {
                    required property int index
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: root.theme.marginS

                    NText {
                      text: blockLoader.blockData && blockLoader.blockData.ordered ? (index + 1) + "." : "\u2022"
                      color: root.theme.mPrimary
                      pointSize: root.theme.fontSizeM
                      Layout.alignment: Qt.AlignTop
                      Layout.preferredWidth: blockLoader.blockData && blockLoader.blockData.ordered ? Math.round(20 * root.theme.uiScaleRatio) : Math.round(12 * root.theme.uiScaleRatio)
                    }

                    NImageText {
                      tooltipApi: root.pluginApi
                      text: root._formatInline(modelData)
                      format: "rich"
                      wrapMode: Text.WordWrap
                      color: root.theme.mOnSurface
                      pointSize: root.theme.fontSizeM
                      Layout.fillWidth: true
                      onLinkActivated: link => root._safeOpenUrl(link)
                    }
                  }
                }
              }
            }

            Component {
              id: imageComponent
              Item {
                width: parent ? parent.width : 0
                implicitHeight: readmeImage.height

                // Through the shared image owner (any format, animation kept); an
                // image that cannot be displayed stays as a labelled placeholder.
                NImageIcon {
                  id: readmeImage
                  readonly property real maxWidth: Math.round(parent.width * 0.8)
                  readonly property var natural: imageState === "ready" ? imageResult : null
                  readonly property real placeholder: Math.round(root.theme.fontSizeXXL * 2 * root.theme.uiScaleRatio)
                  width: natural && natural.width > 0 ? Math.min(natural.width, maxWidth) : failed ? placeholder : 0
                  height: natural && natural.width > 0 ? Math.round(width * natural.height / natural.width) : failed ? placeholder : 0
                  sourceSize: Qt.size(Math.max(1, Math.ceil(maxWidth * Screen.devicePixelRatio)), Math.max(1, Math.ceil(maxWidth * Screen.devicePixelRatio)))
                  fillMode: Image.PreserveAspectFit
                  animationIntent: "preserve"
                  source: {
                    if (!blockLoader.blockData || !blockLoader.blockData.src) return ""
                    var src = blockLoader.blockData.src
                    if (src.indexOf("https://") === 0) {
                      var allowedHosts = [
                        "https://raw.githubusercontent.com/",
                        "https://github.com/",
                        "https://user-images.githubusercontent.com/",
                        "https://img.shields.io/",
                        "https://shields.io/",
                        "https://badgen.net/",
                        "https://i.imgur.com/",
                        "https://cdn.jsdelivr.net/",
                        "https://img.youtube.com/"
                      ]
                      for (var i = 0; i < allowedHosts.length; i++) {
                        if (src.indexOf(allowedHosts[i]) === 0) return src
                      }
                      return ""
                    }
                    if (src.indexOf("http") === 0) return ""
                    return root._readmeBaseUrl + src
                  }
                }
              }
            }

            Component {
              id: blockquoteComponent
              RowLayout {
                width: parent ? parent.width : 0
                spacing: root.theme.marginM

                Rectangle {
                  Layout.preferredWidth: Math.round(3 * root.theme.uiScaleRatio)
                  Layout.fillHeight: true
                  color: root.theme.mPrimary
                  radius: root.theme.radiusXS
                }

                NImageText {
                  tooltipApi: root.pluginApi
                  text: "<i>" + root._formatInline(blockLoader.blockData ? blockLoader.blockData.text : "") + "</i>"
                  format: "rich"
                  wrapMode: Text.WordWrap
                  color: root.theme.mOnSurfaceVariant
                  pointSize: root.theme.fontSizeM
                  Layout.fillWidth: true
                  onLinkActivated: link => root._safeOpenUrl(link)
                }
              }
            }

            Component {
              id: tableComponent
              NImageText {
                tooltipApi: root.pluginApi
                width: parent ? parent.width : 0
                format: "rich"
                wrapMode: Text.WordWrap
                color: root.theme.mOnSurface
                pointSize: root.theme.fontSizeS
                onLinkActivated: link => root._safeOpenUrl(link)

                text: {
                  if (!blockLoader.blockData) return ""
                  var borderColor = root.theme.boxBorderColor.toString()
                  var headerBg = root.theme.mSurfaceVariant.toString()
                  var textColor = root.theme.mOnSurface.toString()
                  var altBg = Qt.alpha(root.theme.mSurfaceVariant, 0.3).toString()

                  var html = '<table cellpadding="6" cellspacing="0" border="1" bordercolor="' + borderColor + '">'

                  // Header
                  if (blockLoader.blockData.headers && blockLoader.blockData.headers.length > 0) {
                    html += '<tr>'
                    for (var h = 0; h < blockLoader.blockData.headers.length; h++) {
                      html += '<th bgcolor="' + headerBg + '" style="color:' + textColor + ';">'
                      html += root._formatInline(blockLoader.blockData.headers[h])
                      html += '</th>'
                    }
                    html += '</tr>'
                  }

                  // Rows
                  var rows = blockLoader.blockData.rows || []
                  for (var r = 0; r < rows.length; r++) {
                    var rowBg = r % 2 === 1 ? ' bgcolor="' + altBg + '"' : ''
                    html += '<tr' + rowBg + '>'
                    for (var c = 0; c < rows[r].length; c++) {
                      html += '<td style="color:' + textColor + ';">'
                      html += root._formatInline(rows[r][c])
                      html += '</td>'
                    }
                    html += '</tr>'
                  }

                  html += '</table>'
                  return html
                }
              }
            }

            Component {
              id: hrComponent
              NDivider {
                width: parent ? parent.width : 0
              }
            }
          }
        }
      }
    }
  }
}
