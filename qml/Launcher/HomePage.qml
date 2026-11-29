import QtQuick
import Launcher 1.0

/*!
    首页：背景图铺满整页；左侧 336px 面板是 88% 白压在图上；
    中间的插件状态是**可滚动列表**（7 条演示数据，超出部分滚动查看），
    底部一键启动固定不动。
*/
Item {
    id: page

    property var app: null
    property bool active: false

    onActiveChanged: if (active) replay()
    Component.onCompleted: replay()

    property var reveals: [classReveal, labelReveal, launchReveal]

    function replay() {
        for (var i = 0; i < reveals.length; ++i)
            reveals[i].play()
        for (var j = 0; j < statusList.count; ++j) {
            var it = statusList.itemAtIndex(j)
            if (it && it.playReveal)
                it.playReveal()
        }
    }

    // ── 背景图：铺满整个页面 ─────────────────────────────────
    Image {
        anchors.fill: parent
        source: Qt.resolvedUrl("../../assets/background.png")
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
    }

    // ── 左：半透明启动面板 ───────────────────────────────────
    Rectangle {
        id: panel
        width: Theme.launchPanelWidth
        height: parent.height
        color: Theme.panelOverImage

        Rectangle {
            anchors.right: parent.right
            width: 1
            height: parent.height
            color: Theme.divider
        }

        // 顶部：模式 + 小标题
        Column {
            id: topCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.topMargin: 20
            spacing: 10

            Reveal {
                id: labelReveal
                index: 1
                width: parent.width
                height: 16
                enterX: -Theme.revealOffsetX
                enterY: 0
                // 这部分先保留实现、暂时不显示（状态改到右下角了）
                visible: false

                Text {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    text: "插件加载状态"
                    color: Theme.textFaint
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
            }
        }

        // 中部：班级图片 + 班级名称（照 PCL 首页的头像 + 账号下拉）
        Reveal {
            id: classReveal
            index: 0
            width: 236
            height: 166
            anchors.horizontalCenter: parent.horizontalCenter
            // 在「按钮组上方」这块区域里竖直居中
            y: Math.max(0, (launchReveal.y - height) / 2)
            enterX: -Theme.revealOffsetX
            enterY: 0

            Column {
                anchors.fill: parent
                spacing: 14

                Image {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 116
                    height: 116
                    source: Qt.resolvedUrl("../../assets/class.png")
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                }

                Rectangle {
                    id: classSelector
                    width: 236
                    height: 36
                    radius: 6
                    color: Theme.surface
                    border.width: 1
                    border.color: classArea.containsMouse ? Theme.accentPaleStrong : Theme.border

                    Behavior on border.color { ColorAnimation { duration: Theme.durFast } }

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: "高一（3）班"
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                    }

                    Icon {
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14
                        height: 14
                        name: "chevronDown"
                        strokeColor: Theme.textDim
                        strokeWidth: 1.8
                    }

                    MouseArea {
                        id: classArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                    }
                }
            }
        }

        // 中部：可滚动的插件状态列表（先保留实现、暂时不显示）
        ListView {
            id: statusList
            visible: false

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: topCol.bottom
            anchors.bottom: launchReveal.top
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.topMargin: 10
            anchors.bottomMargin: 12

            clip: true
            spacing: 10
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            model: [
                { name: "课表同步", meta: "Python · v1.4.2", state: "已就绪", tone: "ok",   progress: 1.0 },
                { name: "课堂计时", meta: "C++ · v0.9.0",    state: "加载中", tone: "busy", progress: 0.62 },
                { name: "作业收集", meta: "Python · v2.0.1", state: "已就绪", tone: "ok",   progress: 1.0 },
                { name: "消息推送", meta: "内置模块",        state: "未启动", tone: "idle", progress: 0.0 },
                { name: "白板协作", meta: "Python · v1.0.0", state: "已就绪", tone: "ok",   progress: 1.0 },
                { name: "随机点名", meta: "Python · v1.2.3", state: "已就绪", tone: "ok",   progress: 1.0 },
                { name: "课堂录屏", meta: "C++ · v0.4.1",    state: "未启动", tone: "idle", progress: 0.0 },
                { name: "课堂互动", meta: "Python · v0.8.0", state: "已就绪", tone: "ok",   progress: 1.0 },
                { name: "设备巡检", meta: "C++ · v0.2.0",    state: "未启动", tone: "idle", progress: 0.0 },
                { name: "数据导出", meta: "Python · v1.1.0", state: "已就绪", tone: "ok",   progress: 1.0 }
            ]

            delegate: Rectangle {
                id: card
                required property var modelData
                required property int index

                width: statusList.width
                height: 58
                radius: 7
                color: Theme.surface
                border.width: 1
                border.color: rowArea.containsMouse ? Theme.accentPaleStrong : Theme.border
                Behavior on border.color { ColorAnimation { duration: Theme.durFast } }

                property real offsetY: Theme.revealOffsetY
                opacity: 0
                transform: Translate { y: card.offsetY }

                function playReveal() {
                    enterAnim.stop()
                    opacity = 0
                    offsetY = Theme.revealOffsetY
                    enterAnim.start()
                }

                Component.onCompleted: playReveal()

                SequentialAnimation {
                    id: enterAnim
                    // 只前几条错峰，滚动出来时才创建的下面的条目不至于等太久
                    PauseAnimation { duration: Math.min(card.index, 6) * Theme.revealStepY }
                    ParallelAnimation {
                        NumberAnimation {
                            target: card; property: "opacity"; to: 1.0
                            duration: Theme.revealDuration; easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: card; property: "offsetY"; to: 0.0
                            duration: Theme.revealDuration; easing.type: Easing.OutCubic
                        }
                    }
                }

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3

                    Text {
                        text: card.modelData.name
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                    Text {
                        text: card.modelData.meta
                        color: Theme.textFaint
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.top: parent.top
                    anchors.topMargin: 13
                    spacing: 5

                    Rectangle {
                        width: 6
                        height: 6
                        radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        color: card.modelData.tone === "ok" ? Theme.ok
                               : (card.modelData.tone === "busy" ? Theme.accent : Theme.textFaint)
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: card.modelData.state
                        color: card.modelData.tone === "ok" ? Theme.ok
                               : (card.modelData.tone === "busy" ? Theme.accent : Theme.textFaint)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                    }
                }

                Rectangle {
                    visible: card.modelData.tone === "busy"
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    anchors.bottomMargin: 7
                    height: 3
                    radius: 1.5
                    color: Theme.surfaceSunken

                    Rectangle {
                        width: parent.width * card.modelData.progress
                        height: parent.height
                        radius: 1.5
                        color: Theme.accent

                        SequentialAnimation on opacity {
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.55; duration: 900; easing.type: Easing.InOutQuad }
                            NumberAnimation { to: 1.0;  duration: 900; easing.type: Easing.InOutQuad }
                        }
                    }
                }

                MouseArea {
                    id: rowArea
                    anchors.fill: parent
                    hoverEnabled: true
                }
            }
        }

        // 列表滚动条（内容超出时才出现）
        Rectangle {
            id: scrollThumb
            width: 4
            radius: 2
            color: "#33000000"
            visible: false
            x: statusList.x + statusList.width - 1
            height: Math.max(26, statusList.height * statusList.height
                             / Math.max(1, statusList.contentHeight))
            y: statusList.y + (statusList.height - height)
               * (statusList.contentY / Math.max(1, statusList.contentHeight - statusList.height))
        }

        // 底部：一键启动（固定）
        Reveal {
            id: launchReveal
            index: 6
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.bottomMargin: 20
            height: 126
            enterX: 0
            enterY: 12

            Column {
                anchors.fill: parent
                spacing: 9

                PButton {
                    width: parent.width
                    height: 54
                    highlight: true
                    text: "一键启动"
                    onClicked: page.startLoading()
                    icon: "play"
                    fontSize: 15
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: "启动器已就绪 · 10 个插件"
                    color: Theme.textFaint
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                }

                // 照 PCL 首页「版本选择 / 版本设置」那一对
                Row {
                    width: parent.width
                    spacing: 8

                    PButton {
                        width: (parent.width - 8) / 2
                        height: 35
                        text: "班级设置"
                        fontSize: 12
                    }

                    PButton {
                        width: (parent.width - 8) / 2
                        height: 35
                        text: "自启动插件列表"
                        fontSize: 12
                    }
                }
            }
        }
    }

    // ══════════ 右下角：插件加载状态 ══════════
    // 每行一句话、最多四行；全部完成后只留一句「插件全部启动完成」。
    property var loadQueue: ["课表同步", "课堂计时", "作业收集", "消息推送", "白板协作"]
    property var loadLines: []
    property int loadIndex: 0
    property bool loading: false
    property bool allDone: false
    property string failedName: ""
    property string failedReason: ""
    property bool retried: false

    function pushLoadLine(name, ok) {
        var arr = loadLines.slice()
        arr.push({ "name": name, "ok": ok })
        loadLines = arr
    }

    function startLoading() {
        loadLines = []
        allDone = false
        loadIndex = 0
        retried = false
        failedName = ""
        loading = true
        loadTick.restart()
    }

    function stepLoading() {
        if (loadIndex >= loadQueue.length) {
            loading = false
            loadTick.stop()
            loadLines = []
            allDone = true
            return
        }

        var name = loadQueue[loadIndex]
        loadIndex += 1

        // 演示：第二个插件第一次加载失败，弹对话框
        if (name === "课堂计时" && !retried) {
            loading = false
            loadTick.stop()
            failedName = name
            failedReason = "进程启动后 3 秒内没有响应握手（端口可能被占用）"
            failDialog.opened = true
            return
        }

        pushLoadLine(name, true)
    }

    function retryLoading() {
        failDialog.opened = false
        retried = true
        loadIndex = Math.max(0, loadIndex - 1)
        loading = true
        loadTick.restart()
    }

    function skipLoading() {
        failDialog.opened = false
        pushLoadLine(failedName, false)
        loading = true
        loadTick.restart()
    }

    Timer {
        id: loadTick
        interval: 320
        repeat: true
        running: false
        onTriggered: page.stepLoading()
    }

    Column {
        id: loadPanel
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 28
        anchors.bottomMargin: 26
        visible: allDone || loadLines.length > 0
        spacing: 0

        Column {
            id: loadColumn
            spacing: 6

            // 全部完成：只留一句
            Row {
                visible: page.allDone
                spacing: 7

                Icon {
                    width: 14
                    height: 14
                    name: "check"
                    strokeColor: Theme.ok
                    strokeWidth: 2.2
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: "插件全部启动完成"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            // 逐条状态：每行一句话、最多四行，前面用对勾 / 叉表示成败
            Repeater {
                model: page.allDone ? []
                                     : (page.loadLines.length > 4
                                        ? page.loadLines.slice(page.loadLines.length - 4)
                                        : page.loadLines)

                delegate: Row {
                    required property var modelData
                    spacing: 7

                    Icon {
                        width: 13
                        height: 13
                        name: modelData.ok ? "check" : "close"
                        strokeColor: modelData.ok ? Theme.ok : Theme.error
                        strokeWidth: 2.2
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: modelData.name + (modelData.ok ? " 加载成功" : " 加载失败")
                        color: modelData.ok ? "#FFFFFF" : "#FFB4AC"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }
    }

    PDialog {
        id: failDialog
        anchors.fill: parent
        title: "插件加载失败"
        message: "「" + page.failedName + "」" + page.failedReason
                 + "\n\n可以重新加载这个插件，或者跳过它继续启动其余插件。"
        primaryText: "重新加载"
        secondaryText: "跳过"
        onPrimaryClicked: page.retryLoading()
        onSecondaryClicked: page.skipLoading()
    }
}