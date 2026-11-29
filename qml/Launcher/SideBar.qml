import QtQuick
import Launcher 1.0

/*!
    页面左侧的二级导航栏（PCL 的 PageXxxLeft）：
    半透明白底压在背景图上，条目逐个从左滑入。

    items 里每项：{ label, icon, closable? }
    closable 的条目右侧会显示 ×，点击发出 closed(index)。
*/
Rectangle {
    id: bar

    property var items: []
    property int currentIndex: 0

    signal selected(int index)
    signal closed(int index)

    function replay() {
        for (var i = 0; i < rep.count; ++i) {
            var it = rep.itemAt(i)
            if (it && it.play)
                it.play()
        }
    }

    width: Theme.sidebarWidth
    color: Theme.sidebarOverImage

    Rectangle {
        anchors.right: parent.right
        width: 1
        height: parent.height
        color: Theme.divider
    }

    Column {
        anchors.top: parent.top
        anchors.topMargin: 12
        width: parent.width
        spacing: 2

        Repeater {
            id: rep
            model: bar.items

            delegate: SideItem {
                required property var modelData
                required property int index
                label: modelData.label
                icon: modelData.icon !== undefined ? modelData.icon : "plugin"
                closable: modelData.closable === true
                itemIndex: index
                enterIndex: index
                selected: bar.currentIndex === index
                onActivated: function (i) { bar.selected(i) }
                onClosed: function (i) { bar.closed(i) }
            }
        }
    }
}
