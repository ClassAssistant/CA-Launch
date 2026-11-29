import QtQuick
import Launcher 1.0

/*!
    二级导航项：图标 + 文字 + 选中指示条；自带「从左滑入」的入场动画。
    closable = true 时右侧出现 ×（用于插件设置这类临时标签）。
*/
Item {
    id: root

    property string label: ""
    property string icon: "plugin"
    property bool selected: false
    property bool closable: false
    property int itemIndex: 0
    property int enterIndex: 0

    signal activated(int index)
    signal closed(int index)

    height: 42
    width: parent ? parent.width : 0

    property real offsetX: -Theme.revealOffsetX
    opacity: 0
    transform: Translate { x: root.offsetX }

    function play() {
        enterAnim.stop()
        opacity = 0
        offsetX = -Theme.revealOffsetX
        enterAnim.start()
    }

    Component.onCompleted: play()

    SequentialAnimation {
        id: enterAnim

        PauseAnimation { duration: root.enterIndex * Theme.revealStepX }

        ParallelAnimation {
            NumberAnimation {
                target: root; property: "opacity"; to: 1.0
                duration: Theme.revealDuration; easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: root; property: "offsetX"; to: 0.0
                duration: Theme.revealDuration; easing.type: Easing.OutCubic
            }
        }
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        radius: 6
        color: root.selected ? Theme.accentPale
                             : (area.containsMouse ? Theme.surfaceAlt : "transparent")
        Behavior on color { ColorAnimation { duration: Theme.durFast } }
    }

    // 左侧指示条：选中时长出来
    Rectangle {
        width: 3
        radius: 1.5
        color: Theme.accent
        x: 0
        anchors.verticalCenter: parent.verticalCenter
        height: root.selected ? 18 : 0
        Behavior on height { NumberAnimation { duration: Theme.durBase; easing.type: Easing.OutCubic } }
    }

    Icon {
        id: ic
        name: root.icon
        width: 16
        height: 16
        x: 26
        anchors.verticalCenter: parent.verticalCenter
        strokeColor: root.selected ? Theme.accent : Theme.textDim
        strokeWidth: 1.8
        Behavior on strokeColor { ColorAnimation { duration: Theme.durFast } }
    }

    Text {
        anchors.left: ic.right
        anchors.leftMargin: 10
        anchors.right: root.closable ? closeBtn.left : parent.right
        anchors.rightMargin: root.closable ? 4 : 10
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        color: root.selected ? Theme.accent : Theme.text
        font.family: Theme.fontFamily
        font.pixelSize: 13
        font.weight: root.selected ? Font.DemiBold : Font.Normal
        elide: Text.ElideRight
        Behavior on color { ColorAnimation { duration: Theme.durFast } }
    }

    // 关闭按钮（临时标签用）
    Item {
        id: closeBtn
        visible: root.closable
        width: 22
        height: 22
        z: 2                                  // 必须压在整行的点击区上面
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter

        Rectangle {
            anchors.fill: parent
            radius: 4
            color: closeArea.containsMouse ? Theme.surfaceSunken : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.durFast } }
        }

        Icon {
            anchors.centerIn: parent
            width: 12
            height: 12
            name: "close"
            strokeColor: closeArea.containsMouse ? Theme.text : Theme.textFaint
            strokeWidth: 2.0
        }

        MouseArea {
            id: closeArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.closed(root.itemIndex)
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated(root.itemIndex)
    }
}
