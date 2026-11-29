import QtQuick
import Launcher 1.0

/*!
    卡片：白底、8px 圆角、1px 描边，外面一层极淡的投影。
*/
Item {
    id: root

    property int padding: 16
    property alias radius: bg.radius
    property alias borderColor: bg.border.color
    property bool flat: false

    default property alias contentData: holder.data

    Rectangle {
        anchors.fill: bg
        anchors.margins: -1
        radius: bg.radius + 1
        color: "#10142044"
        visible: !root.flat
        z: -1
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: Theme.radiusCard
        color: Theme.surface
        border.width: 1
        border.color: Theme.border
    }

    Item {
        id: holder
        anchors.fill: parent
        anchors.margins: root.padding
    }
}
