import QtQuick
import Launcher 1.0

/*!
    自动化页：背景图铺满，左侧二级导航（MSP 管理 / 自动化编辑）。
*/
Item {
    id: page

    property var app: null
    property bool active: false
    property int subIndex: 0

    // 切页签时左栏和内容一起入场；只是切左侧标签时，左栏不动，只有右侧弹入
    onActiveChanged: if (active) { replaySidebar(); replayContent() }
    onSubIndexChanged: replayContent()
    Component.onCompleted: { replaySidebar(); replayContent() }

    function replaySidebar() {
        sidebar.replay()
    }

    function replayContent() {
        if (subIndex === 0) {
            mspPop.restart()
            mspHeader.play()
            for (var i = 0; i < nodeRep.count; ++i) {
                var a = nodeRep.itemAt(i)
                if (a && a.playReveal)
                    a.playReveal()
            }
        } else {
            editorPop.restart()
            editorHeader.play()
            editorLeft.play()
            editorCanvas.play()
        }
    }

    // 右侧内容整体轻微"弹出"
    SequentialAnimation {
        id: mspPop
        NumberAnimation {
            target: msp; property: "scale"; from: 0.988; to: 1.0
            duration: 200; easing.type: Easing.OutCubic
        }
    }

    SequentialAnimation {
        id: editorPop
        NumberAnimation {
            target: editor; property: "scale"; from: 0.988; to: 1.0
            duration: 200; easing.type: Easing.OutCubic
        }
    }

    Image {
        anchors.fill: parent
        source: Qt.resolvedUrl("../../assets/background.png")
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
    }

    SideBar {
        id: sidebar
        height: parent.height
        items: [
            { label: "MSP 管理",   icon: "network" },
            { label: "自动化编辑", icon: "edit" }
        ]
        currentIndex: page.subIndex
        onSelected: function (i) { page.subIndex = i }
    }

    // ══════════ MSP 管理 ══════════
    Item {
        id: msp
        anchors.left: sidebar.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: 18
        opacity: page.subIndex === 0 ? 1 : 0
        visible: opacity > 0
        z: page.subIndex === 0 ? 2 : 1
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Column {
            anchors.fill: parent
            spacing: 12

            Reveal {
                id: mspHeader
                index: 0
                width: parent.width
                height: 40
                enterX: 0
                enterY: Theme.revealOffsetY

                Item {
                    anchors.fill: parent

                    Column {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            text: "MSP 管理"
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: "3 个节点在线 · 本机发现"
                            color: Theme.textOnDarkDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        PButton { text: "重新扫描"; icon: "network" }
                        PButton { text: "添加节点"; icon: "plugin"; highlight: true }
                    }
                }
            }

            Repeater {
                id: nodeRep
                model: [
                    { id: "launcher",    role: "启动器",   tools: "12", state: "在线", tone: "ok"   },
                    { id: "course_sync", role: "课表插件", tools: "5",  state: "在线", tone: "ok"   },
                    { id: "class_timer", role: "计时插件", tools: "4",  state: "离线", tone: "idle" }
                ]

                delegate: PCard {
                    id: nodeCard
                    required property var modelData
                    required property int index

                    width: parent.width
                    height: 70
                    padding: 16

                    property real offsetY: Theme.revealOffsetY
                    opacity: 0
                    transform: Translate { y: nodeCard.offsetY }

                    function playReveal() {
                        enterAnim.stop()
                        opacity = 0
                        offsetY = Theme.revealOffsetY
                        enterAnim.start()
                    }

                    Component.onCompleted: playReveal()

                    SequentialAnimation {
                        id: enterAnim
                        PauseAnimation { duration: (1 + nodeCard.index) * Theme.revealStepY }
                        ParallelAnimation {
                            NumberAnimation {
                                target: nodeCard; property: "opacity"; to: 1.0
                                duration: Theme.revealDuration; easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: nodeCard; property: "offsetY"; to: 0.0
                                duration: Theme.revealDuration; easing.type: Easing.OutCubic
                            }
                        }
                    }

                    Rectangle {
                        id: dotBox
                        width: 34
                        height: 34
                        radius: 9
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.accentPale

                        Icon {
                            anchors.centerIn: parent
                            width: 17
                            height: 17
                            name: "network"
                            strokeColor: Theme.accent
                            strokeWidth: 1.8
                        }
                    }

                    Column {
                        anchors.left: dotBox.right
                        anchors.leftMargin: 13
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Text {
                            text: nodeCard.modelData.id
                            color: Theme.text
                            font.family: "Consolas"
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: nodeCard.modelData.role + " · " + nodeCard.modelData.tools + " 个工具"
                            color: Theme.textFaint
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Rectangle {
                            width: 6
                            height: 6
                            radius: 3
                            anchors.verticalCenter: parent.verticalCenter
                            color: nodeCard.modelData.tone === "ok" ? Theme.ok : Theme.textFaint
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: nodeCard.modelData.state
                            color: nodeCard.modelData.tone === "ok" ? Theme.ok : Theme.textFaint
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                        Item { width: 6; height: 1 }
                        PButton { text: "详情"; ghost: true; height: 28; paddingH: 10 }
                    }
                }
            }

            Item { width: 1; height: 1 }
        }
    }

    // ══════════ 自动化编辑 ══════════
    Item {
        id: editor
        anchors.left: sidebar.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: 18
        opacity: page.subIndex === 1 ? 1 : 0
        visible: opacity > 0
        z: page.subIndex === 1 ? 2 : 1
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Column {
            anchors.fill: parent
            spacing: 12

            Reveal {
                id: editorHeader
                index: 0
                width: parent.width
                height: 40
                enterX: 0
                enterY: Theme.revealOffsetY

                Item {
                    anchors.fill: parent

                    Column {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            text: "自动化编辑"
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: "未命名流程 · 草稿"
                            color: Theme.textOnDarkDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        PButton { text: "预览"; icon: "play" }
                        PButton { text: "保存"; icon: "check"; highlight: true }
                    }
                }
            }

            Row {
                width: parent.width
                height: parent.height - 52
                spacing: 12

                Reveal {
                    id: editorLeft
                    index: 1
                    width: 232
                    height: parent.height
                    enterX: -Theme.revealOffsetX
                    enterY: 0

                    PCard {
                        anchors.fill: parent
                        padding: 12

                        Column {
                            anchors.fill: parent
                            spacing: 6

                            Text {
                                text: "步骤"
                                color: Theme.textFaint
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }

                            Repeater {
                                model: [
                                    { n: "1", t: "上课铃响", s: "触发器" },
                                    { n: "2", t: "打开课表", s: "动作" },
                                    { n: "3", t: "推送提醒", s: "动作" },
                                    { n: "4", t: "记录日志", s: "动作" },
                                    { n: "5", t: "下课铃响", s: "触发器" }
                                ]

                                delegate: Rectangle {
                                    required property var modelData
                                    width: parent.width
                                    height: 40
                                    radius: 6
                                    color: stepArea.containsMouse ? Theme.surfaceAlt : "transparent"
                                    Behavior on color { ColorAnimation { duration: Theme.durFast } }

                                    Rectangle {
                                        id: num
                                        width: 20
                                        height: 20
                                        radius: 10
                                        anchors.left: parent.left
                                        anchors.leftMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: Theme.accentPale
                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.n
                                            color: Theme.accent
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            font.weight: Font.DemiBold
                                        }
                                    }

                                    Column {
                                        anchors.left: num.right
                                        anchors.leftMargin: 9
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 1
                                        Text {
                                            text: modelData.t
                                            color: Theme.text
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                        }
                                        Text {
                                            text: modelData.s
                                            color: Theme.textFaint
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                        }
                                    }

                                    MouseArea {
                                        id: stepArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                    }
                                }
                            }

                            PButton {
                                width: parent.width
                                text: "添加步骤"
                                icon: "plugin"
                                ghost: true
                                height: 30
                            }
                        }
                    }
                }

                Reveal {
                    id: editorCanvas
                    index: 2
                    width: parent.width - 244
                    height: parent.height
                    enterX: 0
                    enterY: 18

                    PCard {
                        anchors.fill: parent
                        padding: 16

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: Theme.surfaceAlt
                            border.width: 1
                            border.color: Theme.border

                            Column {
                                anchors.centerIn: parent
                                spacing: 8

                                Icon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 30
                                    height: 30
                                    name: "edit"
                                    strokeColor: Theme.textFaint
                                    strokeWidth: 1.4
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "流程画布"
                                    color: Theme.textDim
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "这一版只做界面，拖拽与执行都还没有接"
                                    color: Theme.textFaint
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
