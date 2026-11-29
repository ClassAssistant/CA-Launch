import QtQuick
import Launcher 1.0

/*!
    入场容器：把内容包进来后，它会按 index 依次从指定方向滑入并淡入。

    用法：
        Reveal { index: 2; enterX: -18; enterY: 0; width: parent.width; height: 58
            Rectangle { anchors.fill: parent; ... }
        }

    重新播放：调用 play()。
*/
Item {
    id: root

    property int index: 0
    property int step: Theme.revealStepX
    property int duration: Theme.revealDuration
    property real enterX: -Theme.revealOffsetX
    property real enterY: 0
    property bool autoPlay: true

    // 位移用属性 + transform 做，不影响父级布局
    property real offsetX: enterX
    property real offsetY: enterY

    default property alias content: box.data

    opacity: 0
    transform: Translate { x: root.offsetX; y: root.offsetY }

    Item {
        id: box
        anchors.fill: parent
    }

    Component.onCompleted: if (autoPlay) play()

    function play() {
        seq.stop()
        opacity = 0
        offsetX = enterX
        offsetY = enterY
        seq.start()
    }

    SequentialAnimation {
        id: seq

        PauseAnimation { duration: root.index * root.step }

        ParallelAnimation {
            NumberAnimation {
                target: root; property: "opacity"; to: 1.0
                duration: root.duration; easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: root; property: "offsetX"; to: 0.0
                duration: root.duration; easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: root; property: "offsetY"; to: 0.0
                duration: root.duration; easing.type: Easing.OutCubic
            }
        }
    }
}
