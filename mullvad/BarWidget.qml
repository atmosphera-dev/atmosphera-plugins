import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

Item {
	readonly property var theme: pluginApi?.theme ?? null
	id: root

	property var pluginApi: null
	readonly property var hostLayout: pluginApi?.layoutFor(root)
	property ShellScreen screen
	property string widgetId: ""
	property string section: ""
	property int sectionWidgetIndex: -1
	property int sectionWidgetsCount: 0

	readonly property string screenName: screen ? screen.name : ""
	readonly property string barPosition: root.hostLayout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
	readonly property bool isVertical: root.hostLayout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")

	readonly property var main: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext)
	readonly property string vpnState: main?.state ?? "disconnected"
	readonly property bool locked: main?.locked ?? false
	readonly property bool installed: main?.installed ?? false

	readonly property color stateColor: {
		if (!installed) return root.theme.mError
		if (vpnState === "connected") return root.theme.mPrimary
		if (vpnState === "connecting" || vpnState === "disconnecting") return root.theme.mTertiary
		if (locked) return root.theme.mError
		if (vpnState === "error") return root.theme.mError
		return root.theme.mOnSurface
	}

	property real margins: root.theme.marginM * 2

	readonly property real contentWidth: isVertical ? (root.hostLayout?.capsuleHeight ?? root.theme.capsuleHeight) : Math.round(layout.implicitWidth + margins)
	readonly property real contentHeight: isVertical ? Math.round(layout.implicitHeight + margins) : (root.hostLayout?.capsuleHeight ?? root.theme.capsuleHeight)

	implicitWidth: contentWidth
	implicitHeight: contentHeight

	Layout.alignment: Qt.AlignVCenter

	Rectangle {
		id: visualCapsule
		x: root.theme.pixelAlignCenter(parent.width, width)
		y: root.theme.pixelAlignCenter(parent.height, height)
		width: root.contentWidth
		height: root.contentHeight
		radius: root.theme.radiusM
		color: root.theme.capsuleColor
		border.color: root.theme.capsuleBorderColor
		border.width: root.theme.capsuleBorderWidth

		Item {
			id: layout
			anchors.verticalCenter: parent.verticalCenter
			anchors.horizontalCenter: parent.horizontalCenter
			implicitWidth: iconRow.implicitWidth
			implicitHeight: iconRow.implicitHeight

			RowLayout {
				id: iconRow
				spacing: root.theme.marginXS

				AtmoIcon {
					icon: root.installed ? "shield" : "shield-off"
					color: root.stateColor
				}

				NText {
					visible: !root.isVertical && (root.main?.showCityName ?? false) && root.vpnState === "connected"
					text: root.main?.currentLocation?.city || ""
					pointSize: root.theme.fontSizeXS
					color: root.theme.mOnSurface
				}

				NText {
					visible: !root.isVertical && (root.main?.showIp ?? false) && root.vpnState === "connected" && (root.main?.currentLocation?.ipv4 || "").length > 0
					text: root.main?.currentLocation?.ipv4 || ""
					pointSize: root.theme.fontSizeXS
					font.family: Settings.data.ui.fontFixed
					color: root.theme.mOnSurface
				}
			}
		}
	}

	function openWidgetMenu() {
		root.pluginApi?.showContextMenu(root, () => [
			{
				"label": pluginApi?.tr(root.vpnState === "connected" ? "context.disconnect" : "context.connect"),
				"id": "toggle",
				"icon": root.vpnState === "connected" ? "shield-off" : "shield",
				"enabled": root.installed
			},
			{
				"label": pluginApi?.tr("context.open-panel"),
				"id": "panel",
				"icon": "menu"
			}
		], action => {
			if (action === "toggle") root.main?.toggleVpn()
			else if (action === "panel") pluginApi?.openPanel(screen, root)
		})
	}

	function _tooltipText() {
		if (!root.installed) return pluginApi?.tr("state.not-installed")
		if (root.vpnState === "error") return pluginApi?.tr("state.error")
		if (root.vpnState === "connected" && root.main?.currentLocation) {
			var loc = root.main.currentLocation
			return pluginApi?.tr("state.connected") + ": " +
				(loc.city || loc.country) +
				(loc.hostname ? "\n" + loc.hostname : "") +
				(loc.ipv4 ? "\n" + loc.ipv4 : "")
		}
		if (root.locked) return pluginApi?.tr("state.blocked")
		return pluginApi?.tr("state.disconnected")
	}

	MouseArea {
		id: mouseArea
		anchors.fill: parent
		hoverEnabled: true
		cursorShape: Qt.PointingHandCursor
		acceptedButtons: Qt.LeftButton | Qt.RightButton

		onEntered: root.pluginApi?.showTooltip?.(root, root._tooltipText())
		onExited: root.pluginApi?.hideTooltip?.(root)

		onClicked: (mouse) => {
			if (mouse.button === Qt.LeftButton) {
				if ((root.main?.clickAction || "toggle") === "toggle") {
					root.main?.toggleVpn()
				} else {
					pluginApi?.openPanel(root.screen, root)
				}
			} else if (mouse.button === Qt.RightButton) {
				root.openWidgetMenu()
			}
		}
	}
}
