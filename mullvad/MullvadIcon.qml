import QtQuick
import qs.Widgets

Item {
	property var theme
	id: root
	property real pointSize: root.theme.fontSizeL
	property bool applyUiScale: true
	property bool crossed: false
	property color color: root.theme.mOnSurface

	implicitWidth: icon.implicitWidth
	implicitHeight: icon.implicitHeight

	AtmoIcon {
		id: icon
		anchors.centerIn: parent
		icon: "shield"
		pointSize: root.pointSize
		applyUiScale: root.applyUiScale
		color: root.color
	}

	AtmoIcon {
		visible: root.crossed
		anchors.centerIn: parent
		icon: "close"
		pointSize: root.pointSize * 0.7
		applyUiScale: root.applyUiScale
		color: root.color
	}
}
