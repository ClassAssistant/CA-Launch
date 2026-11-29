import QtQuick
import Launcher 1.0

/*!
    标题栏右上角的窗口按钮（在渐变蓝底上用白色图标）。
*/
Item {
    id: root

    property string kind: "min"          // min / max / close
    property bool maximized: false

    signal clicked()

    width: 38
    height: 38

    Rectangle {
        anchors.fill: parent
        radius: 4
        color: area.containsMouse
               ? (root.kind === "close" ? "#E0524A" : "#22FFFFFF")
               : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.durFast } }
    }

    Icon {
        anchors.centerIn: parent
        width: 15
        height: 15
        name: root.kind === "max" ? (root.maximized ? "restore" : "max") : root.kind
        strokeColor: "#FFFFFF"
        strokeWidth: 1.5
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
