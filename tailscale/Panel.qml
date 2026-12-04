pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Widgets
import qs.Portals

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true

  readonly property var mainInstance: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext)

  function copyToClipboard(text) {
    var escaped = text.replace(/'/g, "'\\''")
    Quickshell.execDetached(["sh", "-c", "printf '%s' '" + escaped + "' | wl-copy"])
  }

  // Shared state for context menu
  property string searchQuery: ""

  PortalFilePicker {
    id: sendFilePicker
    title: pluginApi?.tr("file-picker.title")
    selectionMode: "files"
    allowMultiSelection: true
    initialPath: Quickshell.env("HOME") ?? ""
    property string _target: ""

    function openForPeer(peer) {
      if (_target || !mainInstance || !peer) return
      // Resolve Tailscale DNS (not the system HostName) at admission.
      const address = mainInstance.tailscaleName(peer.DNSName) || peer.TailscaleIPs?.[0]
      if (!address) return
      _target = address + ":"
      openFilePicker()
    }

    onCancelled: _target = ""
    onAccepted: function(paths) {
      const target = _target
      _target = ""
      if (mainInstance && target && paths.length)
        mainInstance.sendFilesViaTaildrop(paths, target)
    }
  }


  function filterIPv4(ips) {
    return mainInstance?.filterIPv4(ips) || []
  }

  function normalizeFqdn(fqdn) {
    if (!fqdn) return ""
    return fqdn.endsWith(".") ? fqdn.slice(0, -1) : fqdn
  }

  function peerMatchesSearch(peer, query) {
    var trimmedQuery = (query || "").trim().toLowerCase()
    if (trimmedQuery === "") return true

    var ipv4s = filterIPv4(peer?.TailscaleIPs || []).join(" ")
    var fqdn = normalizeFqdn(peer?.DNSName)
    var tsName = mainInstance ? mainInstance.tailscaleName(peer?.DNSName) : ""
    var searchableText = [
      peer?.HostName || "",
      fqdn,
      tsName,
      ipv4s,
      peer?.OS || ""
    ].join(" ").toLowerCase()

    var tokens = trimmedQuery.split(/\s+/)
    for (var i = 0; i < tokens.length; i++) {
      if (searchableText.indexOf(tokens[i]) === -1) {
        return false
      }
    }
    return true
  }

  function getOSIcon(os) {
    if (!os) return "circle-check"
    switch (os.toLowerCase()) {
      case "linux":
        return "brand-debian"
      case "macos":
        return "brand-apple"
      case "ios":
        return "device-mobile"
      case "android":
        return "device-mobile"
      case "windows":
        return "brand-windows"
      default:
        return "circle-check"
    }
  }



  function requireTerminal() {
    if (!isTerminalConfigured) {
      root.pluginApi?.showToast?.(root, { kind: "error", title: pluginApi?.tr("toast.terminal-not-configured.title"), description: pluginApi?.tr("toast.terminal-not-configured.message"), durationMs: 3000 })
      return false
    }
    return true
  }

  function copyPeerIp(peer) {
    if (peer) {
      var ips = filterIPv4(peer.TailscaleIPs)
      if (ips.length > 0) {
        copyToClipboard(ips[0])
        root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("toast.ip-copied.title"), description: ips[0], icon: "clipboard" })
      }
    }
  }

  function copyPeerFqdn(peer) {
    if (peer) {
      var fqdn = normalizeFqdn(peer.DNSName)
      if (fqdn) {
        copyToClipboard(fqdn)
        root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("toast.fqdn-copied.title"), description: fqdn, icon: "clipboard" })
      }
    }
  }

  function sshToPeer(peer) {
    if (!requireTerminal()) return
    if (peer) {
      var ips = filterIPv4(peer.TailscaleIPs)
      if (ips.length > 0) {
        var target = root.sshUsername.trim() !== "" ? root.sshUsername.trim() + "@" + ips[0] : ips[0]
        Quickshell.execDetached([root.terminalCommand, "-e", "ssh", target])
      }
    }
  }

  function pingPeer(peer) {
    if (!requireTerminal()) return
    if (peer) {
      var ips = filterIPv4(peer.TailscaleIPs)
      if (ips.length > 0) {
        Quickshell.execDetached([root.terminalCommand, "-e", "ping", "-c", root.pingCount.toString(), ips[0]])
      }
    }
  }

  function useExitNode(peer) {
    var ips = filterIPv4(peer.TailscaleIPs)
    if (ips.length > 0 && mainInstance) {
      mainInstance.setExitNode(ips[0])
    }
  }

  function clearExitNode() {
    if (mainInstance) {
      mainInstance.clearExitNode()
    }
  }

  function executePeerAction(action, peer) {
    switch (action) {
      case "copy-ip":
        copyPeerIp(peer)
        break
      case "copy-fqdn":
        copyPeerFqdn(peer)
        break
      case "ssh":
        sshToPeer(peer)
        break
      case "ping":
        pingPeer(peer)
        break
      case "use-exit-node":
        useExitNode(peer)
        break
      case "send-file":
        sendFilePicker.openForPeer(peer)
        break
    }
  }

  function openPeerContextMenu(peer, delegate, mouseX, mouseY) {
    root.pluginApi?.showContextMenu(delegate, () => [
      {
        label: root.pluginApi.tr("context.copy-ip"),
        id: "copy-ip",
        icon: "clipboard"
      },
      {
        label: root.pluginApi.tr("context.copy-fqdn"),
        id: "copy-fqdn",
        icon: "world",
        enabled: root.normalizeFqdn(peer?.DNSName) !== ""
      },
      {
        label: root.pluginApi.tr("context.ssh"),
        id: "ssh",
        icon: "terminal",
        enabled: (peer?.Online || false) && root.isTerminalConfigured
      },
      {
        label: root.pluginApi.tr("context.ping"),
        id: "ping",
        icon: "activity",
        enabled: root.isTerminalConfigured
      },
      {
        label: root.pluginApi.tr("context.use-exit-node"),
        id: "use-exit-node",
        icon: "globe",
        visible: (peer?.ExitNodeOption || false) && !(peer?.ExitNode || false) && (peer?.Online || false)
      },
      {
        label: root.pluginApi.tr("context.send-file"),
        id: "send-file",
        icon: "file-upload",
        visible: root.mainInstance?.taildropEnabled ?? true,
        enabled: peer?.Online || false
      }
    ], action => root.executePeerAction(action, peer), { anchor: Qt.point(mouseX, mouseY), kind: "content" })
  }

  onPluginApiChanged: {
    if (pluginApi && pluginApi.mainInstance) {
      mainInstanceChanged()
    }
  }

  readonly property bool panelReady: pluginApi !== null && mainInstance !== null && mainInstance !== undefined

  readonly property bool hideDisconnected:
    pluginApi?.pluginSettings?.hideDisconnected ??
    pluginApi?.manifest?.metadata?.defaultSettings?.hideDisconnected ??
    false

  readonly property bool hideMullvadExitNodes:
    pluginApi?.pluginSettings?.hideMullvadExitNodes ??
    pluginApi?.manifest?.metadata?.defaultSettings?.hideMullvadExitNodes ??
    true

  readonly property bool showSearchBar:
    pluginApi?.pluginSettings?.showSearchBar ??
    pluginApi?.manifest?.metadata?.defaultSettings?.showSearchBar ??
    false

  readonly property string terminalCommand:
    pluginApi?.pluginSettings?.terminalCommand ||
    pluginApi?.manifest?.metadata?.defaultSettings?.terminalCommand ||
    ""

  readonly property string sshUsername:
    pluginApi?.pluginSettings?.sshUsername ||
    pluginApi?.manifest?.metadata?.defaultSettings?.sshUsername ||
    ""

  readonly property int pingCount:
    pluginApi?.pluginSettings?.pingCount ||
    pluginApi?.manifest?.metadata?.defaultSettings?.pingCount ||
    5

  readonly property string defaultPeerAction:
    pluginApi?.pluginSettings?.defaultPeerAction ||
    pluginApi?.manifest?.metadata?.defaultSettings?.defaultPeerAction ||
    "copy-ip"

  readonly property bool isTerminalConfigured: terminalCommand.trim() !== ""

  readonly property var sortedPeerList: {
    if (!mainInstance?.peerList) return []
    var peers = mainInstance.peerList.slice()
    
    // Filter out disconnected peers if setting is enabled
    if (hideDisconnected) {
      peers = peers.filter(function(peer) {
        return peer.Online === true
      })
    }

    // Filter out Mullvad exit nodes if setting is enabled
    if (hideMullvadExitNodes) {
      peers = peers.filter(function(peer) {
        return !(peer.DNSName || "").endsWith(".mullvad.ts.net.")
      })
    }
    
    peers.sort(function(a, b) {
      // Online peers first
      if (a.Online && !b.Online) return -1
      if (!a.Online && b.Online) return 1
      // Then alphabetically by hostname
      var nameA = (a.HostName || normalizeFqdn(a.DNSName) || "").toLowerCase()
      var nameB = (b.HostName || normalizeFqdn(b.DNSName) || "").toLowerCase()
      return nameA.localeCompare(nameB)
    })
    return peers
  }

  readonly property var filteredPeerList: {
    var query = searchQuery.trim()
    if (!showSearchBar || query === "") return sortedPeerList
    return sortedPeerList.filter(function(peer) {
      return peerMatchesSearch(peer, query)
    })
  }

  readonly property bool searchActive: showSearchBar && searchQuery.trim() !== ""
  readonly property bool searchHasNoResults:
    searchActive &&
    (mainInstance?.tailscaleRunning ?? false) &&
    sortedPeerList.length > 0 &&
    filteredPeerList.length === 0

  property real contentPreferredWidth: panelReady ? 400 * root.theme.uiScaleRatio : 0
  property real contentPreferredHeight: panelReady ? Math.min(620, 310 + sortedPeerList.length * 48) * root.theme.uiScaleRatio : 0

  anchors.fill: parent

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"
    visible: panelReady

    ColumnLayout {
      id: mainContainer
      anchors {
        fill: parent
        margins: root.theme.marginM
      }
      spacing: root.theme.marginL

      NBox {
        Layout.fillWidth: true
        Layout.fillHeight: true

        ColumnLayout {
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM
          clip: true

          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginS

            AtmoIcon {
              icon: "network"
              pointSize: root.theme.fontSizeL
              color: root.theme.mPrimary
            }

            NText {
              text: pluginApi?.tr("panel.title")
              pointSize: root.theme.fontSizeL
              font.weight: root.theme.fontWeightBold
              color: root.theme.mOnSurface
              Layout.fillWidth: true
            }

            NText {
              text: mainInstance?.tailscaleRunning
                ? (mainInstance?.peerList?.length || 0) + " " + (pluginApi?.tr("panel.peers"))
                : (mainInstance?.needsLogin ? pluginApi?.tr("panel.not-authenticated") : pluginApi?.tr("panel.not-connected"))
              pointSize: root.theme.fontSizeS
              color: root.theme.mOnSurfaceVariant
            }
          }

          NText {
            Layout.fillWidth: true
            text: mainInstance?.tailscaleIp || ""
            visible: (mainInstance?.tailscaleRunning ?? false) && (mainInstance?.tailscaleIp ?? false)
            pointSize: root.theme.fontSizeS
            color: mainIpMouseArea.containsMouse ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
            font.family: Settings.data.ui.fontFixed

            MouseArea {
              id: mainIpMouseArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: function() {
                if (mainInstance?.tailscaleIp) {
                  root.copyToClipboard(mainInstance.tailscaleIp)
                  root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("toast.ip-copied.title"), description: mainInstance.tailscaleIp, icon: "clipboard" })
                }
              }
            }
          }

          NComboBox {
            Layout.fillWidth: true
            visible: (mainInstance?.accounts?.length ?? 0) >= 2
            model: (mainInstance?.accounts || []).map(function (a) {
              return { key: a.id, name: a.tailnet || a.account || a.nickname || a.id }
            })
            currentKey: mainInstance?.currentAccountId || ""
            onSelected: function (key) {
              if (mainInstance) {
                mainInstance.switchAccount(key)
              }
            }
            Component.onCompleted: comboBox.Layout.fillWidth = true
          }

          // Exit node status
          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: exitNodeLayout.implicitHeight + root.theme.marginS * 2
            visible: mainInstance?.exitNodeStatus !== null && mainInstance?.exitNodeStatus !== undefined
            color: Qt.alpha(root.theme.mPrimary, 0.1)
            radius: root.theme.radiusS
            border.width: 1
            border.color: Qt.alpha(root.theme.mPrimary, 0.3)

            RowLayout {
              id: exitNodeLayout
              anchors.fill: parent
              anchors.margins: root.theme.marginS
              spacing: root.theme.marginS

              AtmoIcon {
                icon: "globe"
                pointSize: root.theme.fontSizeS
                color: mainInstance?.exitNodeStatus?.Online ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
              }

              ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                NText {
                  text: pluginApi?.tr("panel.exit-node.active")
                  pointSize: root.theme.fontSizeXS
                  font.weight: root.theme.fontWeightMedium
                  color: root.theme.mPrimary
                }

                NText {
                  Layout.fillWidth: true
                  text: {
                    if (!mainInstance?.exitNodeStatus) return ""
                    var ipv4 = filterIPv4(mainInstance.exitNodeStatus.TailscaleIPs)[0]
                    var status = mainInstance.exitNodeStatus.Online ? pluginApi?.tr("panel.exit-node.online") : pluginApi?.tr("panel.exit-node.offline")
                    return ipv4 ? ipv4 + " • " + status : status
                  }
                  pointSize: root.theme.fontSizeXS
                  color: root.theme.mOnSurfaceVariant
                  font.family: Settings.data.ui.fontFixed
                  wrapMode: Text.Wrap
                }
              }
            }
          }

          // Warning banner for missing terminal configuration
          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: terminalWarningLayout.implicitHeight + root.theme.marginM * 2
            visible: !root.isTerminalConfigured
            color: Qt.alpha(root.theme.mError, 0.1)
            radius: root.theme.radiusM
            border.width: 1
            border.color: Qt.alpha(root.theme.mError, 0.3)

            RowLayout {
              id: terminalWarningLayout
              anchors.fill: parent
              anchors.margins: root.theme.marginM
              spacing: root.theme.marginS

              AtmoIcon {
                icon: "alert-circle"
                pointSize: root.theme.fontSizeM
                color: root.theme.mError
              }

              ColumnLayout {
                Layout.fillWidth: true
                spacing: root.theme.marginXS

                NText {
                  text: pluginApi?.tr("panel.terminal-warning.title")
                  pointSize: root.theme.fontSizeS
                  font.weight: root.theme.fontWeightMedium
                  color: root.theme.mError
                }

                NText {
                  Layout.fillWidth: true
                  text: pluginApi?.tr("panel.terminal-warning.message")
                  pointSize: root.theme.fontSizeXS
                  color: root.theme.mOnSurfaceVariant
                  wrapMode: Text.Wrap
                }
              }
            }
          }

          NTextInput {
            id: searchInput
            tooltipApi: root.pluginApi
            Layout.fillWidth: true
            visible: root.showSearchBar && (root.mainInstance?.tailscaleRunning ?? false) && root.sortedPeerList.length > 0
            placeholderText: root.pluginApi?.tr("panel.search-placeholder")
            inputIconName: "search"
            text: root.searchQuery
            onTextChanged: root.searchQuery = searchInput.text

            Keys.onEscapePressed: {
              if (searchInput.text !== "") {
                searchInput.text = ""
              }
            }
          }

          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.alpha(root.theme.mOnSurface, 0.1)
            visible: (root.mainInstance?.tailscaleRunning ?? false) && root.sortedPeerList.length > 0
          }

          Flickable {
            id: peerFlickable
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: peerListColumn.implicitHeight
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            pressDelay: 0
            enabled: !(mainInstance?.accountSwitchInProgress ?? false)
            opacity: enabled ? 1.0 : 0.4

            Behavior on opacity {
              NumberAnimation { duration: root.theme.animationFast }
            }

              ColumnLayout {
              id: peerListColumn
              width: peerFlickable.width
              spacing: root.theme.marginS

              Repeater {
                model: root.filteredPeerList

                delegate: ItemDelegate {
                  required property var modelData
                  id: peerDelegate
                  Layout.fillWidth: true
                  Layout.preferredWidth: peerFlickable.width
                  implicitWidth: peerFlickable.width
                  implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding
                  topPadding: root.theme.marginS
                  bottomPadding: root.theme.marginS
                  leftPadding: root.theme.marginL
                  rightPadding: root.theme.marginL

                  readonly property var peerData: modelData
                  readonly property string peerIp: filterIPv4(peerData.TailscaleIPs)[0] || ""
                  readonly property string peerHostname: peerData.HostName || normalizeFqdn(peerData.DNSName) || "Unknown"
                  readonly property string peerTsName: mainInstance ? mainInstance.tailscaleName(peerData.DNSName) : ""
                  readonly property bool peerOnline: peerData.Online || false

                  background: Rectangle {
                    anchors.fill: parent
                    color: peerDelegate.hovered ? Qt.alpha(root.theme.mPrimary, 0.1) : "transparent"
                    radius: root.theme.radiusM
                    border.width: peerDelegate.hovered ? 1 : 0
                    border.color: Qt.alpha(root.theme.mPrimary, 0.3)
                  }

                  contentItem: RowLayout {
                    spacing: root.theme.marginM

                    AtmoIcon {
                      icon: root.getOSIcon(peerDelegate.peerData.OS)
                      pointSize: root.theme.fontSizeM
                      color: peerDelegate.peerOnline ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
                    }

                    ColumnLayout {
                      spacing: 0
                      Layout.fillWidth: true

                      NText {
                        text: peerDelegate.peerHostname
                        color: root.theme.mOnSurface
                        font.weight: root.theme.fontWeightMedium
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                      }

                      NText {
                        text: peerDelegate.peerTsName
                        pointSize: root.theme.fontSizeXS
                        color: root.theme.mOnSurfaceVariant
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        visible: peerDelegate.peerTsName !== "" && peerDelegate.peerTsName !== peerDelegate.peerHostname
                      }
                    }

                    AtmoIcon {
                      icon: "globe"
                      pointSize: root.theme.fontSizeS
                      color: peerDelegate.peerData.ExitNode ? root.theme.mPrimary : Qt.alpha(root.theme.mOnSurfaceVariant, 0.4)
                      visible: peerDelegate.peerData.ExitNode || peerDelegate.peerData.ExitNodeOption
                      Layout.alignment: Qt.AlignRight
                    }

                    NText {
                      text: peerDelegate.peerIp
                      pointSize: root.theme.fontSizeS
                      color: root.theme.mOnSurfaceVariant
                      font.family: Settings.data.ui.fontFixed
                      visible: peerDelegate.peerIp !== ""
                      Layout.alignment: Qt.AlignRight
                    }
                  }

                  onClicked: {
                    if (peerDelegate.peerIp) {
                      root.executePeerAction(root.defaultPeerAction, peerDelegate.peerData)
                    }
                  }

                  TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: root.openPeerContextMenu(peerDelegate.peerData, peerDelegate, point.position.x, point.position.y)
                  }
                }
              }

              NText {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: root.theme.marginL
                text: root.searchHasNoResults ? root.pluginApi?.tr("panel.no-search-results") : root.pluginApi?.tr("panel.no-peers")
                visible: !(root.mainInstance?.tailscaleRunning ?? false) || root.sortedPeerList.length === 0 || root.searchHasNoResults
                pointSize: root.theme.fontSizeM
                color: root.theme.mOnSurfaceVariant
                horizontalAlignment: Text.AlignHCenter
              }
            }
          }
        }
      }

      // Taildrop receive button
      NButton {
        Layout.fillWidth: true
        visible: (mainInstance?.tailscaleRunning ?? false) && (mainInstance?.taildropEnabled ?? true)
        text: pluginApi?.tr("panel.taildrop.receive")
        icon: "file-download"
        onClicked: {
          if (!mainInstance) return
          mainInstance.startTaildropReceive()
          if (pluginApi) pluginApi.closePanel(pluginApi.panelOpenScreen)
        }
      }

      NButton {
        Layout.fillWidth: true
        visible: mainInstance?.tailscaleRunning ?? false
        text: pluginApi?.tr("panel.admin-console")
        icon: "external-link"
        onClicked: {
          Qt.openUrlExternally("https://login.tailscale.com/admin")
        }
      }

      NButton {
        Layout.fillWidth: true
        visible: mainInstance?.exitNodeStatus !== null && mainInstance?.exitNodeStatus !== undefined
        text: pluginApi?.tr("panel.exit-node.disable")
        icon: "globe-off"
        onClicked: root.clearExitNode()
      }

      NButton {
        Layout.fillWidth: true
        visible: mainInstance?.needsLogin ?? false
        text: pluginApi?.tr("context.login")
        icon: "login"
        backgroundColor: root.theme.mPrimary
        textColor: root.theme.mOnPrimary
        enabled: mainInstance?.tailscaleInstalled ?? false
        onClicked: {
          if (mainInstance) {
            mainInstance.loginTailscale()
          }
        }
      }

      NButton {
        Layout.fillWidth: true
        visible: !(mainInstance?.needsLogin ?? false)
        text: mainInstance?.tailscaleRunning
          ? pluginApi?.tr("context.disconnect")
          : pluginApi?.tr("context.connect")
        icon: mainInstance?.tailscaleRunning ? "plug-x" : "plug"
        backgroundColor: mainInstance?.tailscaleRunning ? root.theme.mError : root.theme.mPrimary
        textColor: mainInstance?.tailscaleRunning ? root.theme.mOnError : root.theme.mOnPrimary
        enabled: mainInstance?.tailscaleInstalled ?? false
        onClicked: {
          if (mainInstance) {
            mainInstance.toggleTailscale()
          }
        }
      }
    }
  }
}
