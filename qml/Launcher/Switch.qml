import QtQuick
import Launcher 1.0

/*!
    开关：PCL 那种小尺寸圆轨 + 白滑块。
*/
Item {
    id: root

    property bool checked: false
    signal toggled()

    implicitWidth: 38
    implicitHeight: 21
    opacity: enabled ? 1.0 : 0.45

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: root.checked
               ? (area.pressed ? Theme.accentDark : Theme.accent)
               : (area.containsMouse ? "#C9D0DB" : "#D5DAE3")
        Behavior on color { ColorAnimation { duration: Theme.durFast } }
    }

    Rectangle {
        id: knob
        width: 17
        height: 17
        radius: 8.5
        y: (root.height - height) / 2
        x: root.checked ? root.width - width - 2 : 2
        color: "#FFFFFF"
        Behavior on x { NumberAnimation { duration: Theme.durBase; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.checked = !root.checked
            root.toggled()
        }
    }
}
