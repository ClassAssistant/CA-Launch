import QtQuick
import Launcher 1.0

/*!
    按钮：对应 PCL 的 MyButton。
    highlight = 主题色实心；否则白底 + 描边。
*/
Item {
    id: root

    property string text: ""
    property string icon: ""
    property bool highlight: false
    property bool ghost: false          // 无底色，仅 hover 时浅浅一层
    property int paddingH: 16
    property int fontSize: 13

    signal clicked()

    implicitWidth: Math.max(64, row.implicitWidth + paddingH * 2)
    implicitHeight: 34
    opacity: enabled ? 1.0 : 0.45
    scale: area.pressed && enabled ? 0.985 : 1.0

    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: Theme.radiusButton
        color: {
            if (root.highlight)
                return area.pressed ? Theme.accentDark
                                    : (area.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent)
            if (root.ghost)
                return area.containsMouse ? Theme.accentPale : "transparent"
            return area.pressed ? Theme.surfaceSunken
                                : (area.containsMouse ? Theme.surfaceAlt : Theme.surface)
        }
        border.width: (root.highlight || root.ghost) ? 0 : 1
        border.color: area.containsMouse ? Theme.accentPaleStrong : Theme.border

        Behavior on color { ColorAnimation { duration: Theme.durFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.durFast } }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        Icon {
            name: root.icon
            width: 15
            height: 15
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            strokeColor: root.highlight ? Theme.accentText : Theme.textDim
            strokeWidth: 1.9
        }

        Text {
            text: root.text
            visible: root.text !== ""
            anchors.verticalCenter: parent.verticalCenter
            color: root.highlight ? Theme.accentText : (root.ghost ? Theme.accent : Theme.text)
            font.family: Theme.fontFamily
            font.pixelSize: root.fontSize
            font.weight: root.highlight ? Font.DemiBold : Font.Normal
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
