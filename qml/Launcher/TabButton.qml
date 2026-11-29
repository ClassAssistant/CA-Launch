import QtQuick
import Launcher 1.0

/*!
    顶部标签（PCL 标题栏中间那一组）。
    选中态是白色药丸底 + 主色文字（照 PCL 的 MyRadioButton），未选中是白字。
*/
Item {
    id: root

    property string text: ""
    property string icon: "home"
    property bool active: false
    property int tabIndex: 0

    signal activated(int index)

    width: 104
    height: Theme.titleBarHeight
    scale: area.pressed ? 0.97 : 1.0

    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

    // 药丸底：只在选中时出现，淡入 + 轻微放大
    Rectangle {
        id: pill
        anchors.centerIn: parent
        width: Math.min(root.width - 10, row.width + 28)
        height: 28
        radius: 14
        color: "#FFFFFF"
        opacity: root.active ? 1.0 : 0.0
        scale: root.active ? 1.0 : 0.92

        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        Icon {
            name: root.icon
            width: 16
            height: 16
            anchors.verticalCenter: parent.verticalCenter
            strokeColor: root.active ? Theme.accent : "#FFFFFF"
            strokeWidth: 1.8
            opacity: root.active ? 1.0 : (area.containsMouse ? 0.95 : 0.78)
            Behavior on strokeColor { ColorAnimation { duration: Theme.durFast } }
            Behavior on opacity { NumberAnimation { duration: Theme.durFast } }
        }

        Text {
            text: root.text
            anchors.verticalCenter: parent.verticalCenter
            color: root.active ? Theme.accent : "#FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: root.active ? Font.DemiBold : Font.Normal
            opacity: root.active ? 1.0 : (area.containsMouse ? 0.92 : 0.76)
            Behavior on color { ColorAnimation { duration: Theme.durFast } }
            Behavior on opacity { NumberAnimation { duration: Theme.durFast } }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated(root.tabIndex)
    }
}
