import QtQuick
import Launcher 1.0

/*!
    插件页 →「自启动插件列表」子页。

    上：当前自启动列表里的插件（每条右侧「删除」）
    下：已安装但不在该列表里的插件（每条右侧「加入」）
    顶部：多张列表的切换、新建，以及自启动总开关。
*/
Item {
    id: root

    property var plugins: []          // 已安装插件（PluginPage 传入）
    property bool active: false

    property var cfg: ({ enabled: true, activeList: "", lists: [] })
    property string newListName: ""
    property bool creating: false

    signal changed()

    onActiveChanged: if (active) { refresh(); replay() }
    Component.onCompleted: {
        refresh()
        Qt.callLater(refresh)   // 上下文属性就绪后再刷一次，防止首帧读到空列表
    }

    // ── 数据 ──────────────────────────────────────────────
    function refresh() {
        try {
            cfg = JSON.parse(Autostart.stateJson())
        } catch (e) {
            cfg = ({ "enabled": true, "activeList": "", "lists": [] })
        }
    }

    property var lists: cfg.lists || []

    property var current: {
        var ls = cfg.lists || []
        for (var i = 0; i < ls.length; ++i)
            if (ls[i].id === cfg.activeList)
                return ls[i]
        return ls.length > 0 ? ls[0] : ({ "id": "", "name": "", "plugins": [] })
    }

    function pluginById(id) {
        for (var i = 0; i < plugins.length; ++i)
            if (plugins[i].id === id)
                return plugins[i]
        return ({ "id": id, "name": id, "version": "", "iconUrl": "", "error": "" })
    }

    // 上表：列表里的插件
    property var inList: {
        var ids = current.plugins || []
        var out = []
        for (var i = 0; i < ids.length; ++i) {
            var p = pluginById(ids[i])
            p.inList = true
            out.push(p)
        }
        return out
    }

    // 下表：不在列表里的已安装插件
    property var outList: {
        var ids = current.plugins || []
        var out = []
        for (var i = 0; i < plugins.length; ++i) {
            if (ids.indexOf(plugins[i].id) < 0)
                out.push(plugins[i])
        }
        return out
    }

    // ── 操作 ──────────────────────────────────────────────
    function ensureReady() {
        if (!current.id)
            refresh()
    }

    function addPlugin(id) {
        ensureReady()
        Autostart.addPlugin(current.id, id)
        refresh()
        changed()
    }

    function removePlugin(id) {
        ensureReady()
        Autostart.removePlugin(current.id, id)
        refresh()
        changed()
    }

    function selectList(id) {
        ensureReady()
        Autostart.setActiveList(id)
        refresh()
        changed()
    }

    function toggleEnabled(v) {
        Autostart.setEnabled(v)
        refresh()
        changed()
    }

    function createList() {
        var name = newListName.trim()
        if (name === "")
            name = "列表 " + (lists.length + 1)
        Autostart.createList(name)
        newListName = ""
        creating = false
        refresh()
        changed()
    }

    function removeList(id) {
        Autostart.deleteList(id)
        refresh()
        changed()
    }

    // ── 入场 ──────────────────────────────────────────────
    function replay() {
        headReveal.play()
        chipsReveal.play()
        inHeaderReveal.play()
        outHeaderReveal.play()
        for (var i = 0; i < inList2.count; ++i) {
            var a = inList2.itemAtIndex(i)
            if (a && a.playReveal) a.playReveal()
        }
        for (var j = 0; j < outList2.count; ++j) {
            var b = outList2.itemAtIndex(j)
            if (b && b.playReveal) b.playReveal()
        }
    }

    // ── 头部 ──────────────────────────────────────────────
    Reveal {
        id: headReveal
        index: 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 42
        enterX: 0
        enterY: Theme.revealOffsetY

        Item {
            anchors.fill: parent

            Column {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                    text: "自启动插件列表"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                }
                Text {
                    text: "启动器「一键启动」时按这里选的列表依次启动"
                    color: Theme.textOnDarkDim
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: cfg.enabled ? "自启动已开启" : "自启动已关闭"
                    color: cfg.enabled ? Theme.textOnDarkDim : "#FFD8A8"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                }

                Switch {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: cfg.enabled
                    onToggled: root.toggleEnabled(checked)
                }
            }
        }
    }

    // ── 列表选择 ──────────────────────────────────────────
    Reveal {
        id: chipsReveal
        index: 1
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: headReveal.bottom
        anchors.topMargin: 4
        height: root.creating ? 96 : 56
        enterX: 0
        enterY: Theme.revealOffsetY

        Item {
            anchors.fill: parent

            Flow {
                id: chips
                width: parent.width
                spacing: 8

                Repeater {
                    model: root.lists

                    delegate: Rectangle {
                        required property var modelData
                        required property int index

                        width: chipText.implicitWidth + (modelData.id === root.current.id ? 52 : 26)
                        height: 30
                        radius: 15
                        color: modelData.id === root.current.id ? Theme.accent : Theme.surface
                        border.width: 1
                        border.color: modelData.id === root.current.id ? Theme.accent : Theme.border

                        property bool hovered: false

                        Row {
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                id: chipText
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.name + " · " + (modelData.plugins ? modelData.plugins.length : 0)
                                color: modelData.id === root.current.id ? "#FFFFFF" : Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: modelData.id === root.current.id ? Font.DemiBold : Font.Normal
                            }

                            // 删除这张列表（至少保留一张）
                            Item {
                                visible: modelData.id === root.current.id && root.lists.length > 1
                                width: 16
                                height: 16
                                anchors.verticalCenter: parent.verticalCenter

                                Icon {
                                    anchors.centerIn: parent
                                    width: 11
                                    height: 11
                                    name: "close"
                                    strokeColor: root.current.id === modelData.id ? "#FFFFFF" : Theme.textDim
                                    strokeWidth: 2.0
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.removeList(modelData.id)
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectList(modelData.id)
                        }
                    }
                }

                // 新建列表
                Rectangle {
                    width: 58
                    height: 30
                    radius: 15
                    color: "transparent"
                    border.width: 1
                    border.color: Theme.border

                    Text {
                        anchors.centerIn: parent
                        text: "＋ 新建"
                        color: Theme.textOnDarkDim
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.creating = true
                            nameInput.forceActiveFocus()
                        }
                    }
                }
            }

            // 新建输入框（点「＋ 新建」后出现）
            Row {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.topMargin: 38
                width: 240
                height: 30
                spacing: 8
                visible: root.creating

                Rectangle {
                    width: 150
                    height: 30
                    radius: 7
                    color: Theme.surface
                    border.width: 1
                    border.color: nameInput.activeFocus ? Theme.accent : Theme.border

                    TextInput {
                        id: nameInput
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        selectionColor: Theme.accentPale
                        onTextChanged: root.newListName = text
                        onAccepted: root.createList()
                        Keys.onEscapePressed: {
                            root.creating = false
                            root.newListName = ""
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: nameInput.text === ""
                            text: "列表名称，回车确认"
                            color: Theme.textFaint
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                    }
                }

                PButton {
                    height: 30
                    paddingH: 12
                    text: "确定"
                    highlight: true
                    fontSize: 12
                    onClicked: root.createList()
                }
            }
        }
    }

    // ══════════ 上：自启动列表 ══════════
    Reveal {
        id: inHeaderReveal
        index: 2
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: chipsReveal.bottom
        anchors.topMargin: 10
        height: 22
        enterX: 0
        enterY: Theme.revealOffsetY

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "自启动（" + root.current.name + "） · " + root.inList.length + " 个"
            color: Theme.textOnDarkDim
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
    }

    ListView {
        id: inList2
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: inHeaderReveal.bottom
        anchors.topMargin: 6
        height: Math.max(56, Math.min(root.inList.length, 3) * 54)
        clip: true
        spacing: 6
        boundsBehavior: Flickable.StopAtBounds
        model: root.inList

        delegate: Rectangle {
            id: inRow
            required property var modelData
            required property int index

            width: inList2.width
            height: 54
            radius: 8
            color: Theme.surface
            border.width: 1
            border.color: Theme.border

            opacity: 0

            function playReveal() { anim.restart() }
            Component.onCompleted: playReveal()

            SequentialAnimation {
                id: anim
                PauseAnimation { duration: inRow.index * 40 }
                NumberAnimation {
                    target: inRow; property: "opacity"; to: 1
                    duration: 220; easing.type: Easing.OutCubic
                }
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Rectangle {
                    width: 32
                    height: 32
                    radius: 8
                    color: Theme.accentPale
                    anchors.verticalCenter: parent.verticalCenter

                    Image {
                        anchors.fill: parent
                        anchors.margins: 5
                        source: modelData.iconUrl
                        visible: modelData.iconUrl !== ""
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: modelData.iconUrl === ""
                        text: String(modelData.name).substring(0, 1)
                        color: Theme.accent
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        text: modelData.name
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                    Text {
                        text: modelData.version ? ("v" + modelData.version) : modelData.id
                        color: Theme.textFaint
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                    }
                }
            }

            PButton {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                height: 28
                paddingH: 14
                text: "删除"
                onClicked: root.removePlugin(modelData.id)
            }
        }
    }

    // ══════════ 下：现有插件 ══════════
    Reveal {
        id: outHeaderReveal
        index: 3
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: inList2.bottom
        anchors.topMargin: 12
        height: 22
        enterX: 0
        enterY: Theme.revealOffsetY

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "现有插件 · " + root.outList.length + " 个（未加入）"
            color: Theme.textOnDarkDim
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
    }

    ListView {
        id: outList2
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: outHeaderReveal.bottom
        anchors.topMargin: 6
        anchors.bottom: parent.bottom
        clip: true
        spacing: 6
        boundsBehavior: Flickable.StopAtBounds
        model: root.outList

        delegate: Rectangle {
            id: outRow
            required property var modelData
            required property int index

            width: outList2.width
            height: 54
            radius: 8
            color: Theme.surface
            border.width: 1
            border.color: Theme.border

            opacity: 0
            function playReveal() { anim2.restart() }
            Component.onCompleted: playReveal()

            SequentialAnimation {
                id: anim2
                PauseAnimation { duration: outRow.index * 40 }
                NumberAnimation {
                    target: outRow; property: "opacity"; to: 1
                    duration: 220; easing.type: Easing.OutCubic
                }
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Rectangle {
                    width: 32
                    height: 32
                    radius: 8
                    color: Theme.accentPale
                    anchors.verticalCenter: parent.verticalCenter

                    Image {
                        anchors.fill: parent
                        anchors.margins: 5
                        source: modelData.iconUrl
                        visible: modelData.iconUrl !== ""
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: modelData.iconUrl === ""
                        text: String(modelData.name).substring(0, 1)
                        color: Theme.accent
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        text: modelData.name
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                    Text {
                        text: modelData.description || modelData.id
                        width: outList2.width - 190
                        color: Theme.textFaint
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }
                }
            }

            PButton {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                height: 28
                paddingH: 14
                text: "加入"
                highlight: true
                enabled: modelData.error === ""
                onClicked: root.addPlugin(modelData.id)
            }
        }
    }
}
