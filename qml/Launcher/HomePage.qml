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

    // ── 首页左侧的「自启动」面板 ────────────────────────────
    property bool autoMode: false
    property var autoCfg: ({ "enabled": true, "list": ({ "id": "", "name": "", "plugins": [] }) })
    property var autoStatus: ({})
    property var pluginInfo: []

    function pluginById(id) {
        for (var i = 0; i < pluginInfo.length; ++i)
            if (pluginInfo[i].id === id)
                return pluginInfo[i]
        return ({ "id": id, "name": id, "iconUrl": "", "version": "" })
    }

    function refreshAuto() {
        try {
            pluginInfo = JSON.parse(Plugins.listJson())
        } catch (e) {
            pluginInfo = []
        }
        try {
            autoCfg = JSON.parse(Autostart.activeJson())
        } catch (e2) {
            autoCfg = ({ "enabled": true, "list": ({ "id": "", "name": "", "plugins": [] }) })
        }
        var ids = (autoCfg.list && autoCfg.list.plugins) ? autoCfg.list.plugins : []
        var m = ({})
        for (var i = 0; i < ids.length; ++i)
            m[ids[i]] = Plugins.isRunning(ids[i])
        autoStatus = m
    }

    function enterAutoMode() {
        refreshAuto()
        autoMode = true
        autoReveal.play()
    }

    function leaveAutoMode() {
        autoMode = false
        replay()
    }

    Timer {
        running: page.autoMode
        interval: 1000
        repeat: true
        onTriggered: page.refreshAuto()
    }

    onActiveChanged: if (active) replay()
    Component.onCompleted: {
        replay()
        // 先把自启动清单读进来，底部那行「自启动列表 · N 个插件」才不会显示 0
        refreshAuto()
    }

    // ── 启动器打开时自动拉起「自启动列表」────────────────────
    function autostartOnBoot() {
        refreshAuto()
        if (!autoCfg.enabled)
            return
        if (activeIds().length === 0)
            return
        startLoading()
    }

    Timer {
        id: bootAutostart
        interval: 900          // 等窗口显示完再拉，避免插件窗口被压到后面
        repeat: false
        running: typeof Runtime !== "undefined" && Runtime !== null && Runtime.allowAutostart
        onTriggered: page.autostartOnBoot()
    }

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
            visible: !page.autoMode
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
            visible: !page.autoMode
            index: 6
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.bottomMargin: 20
            height: 136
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
                    text: "自启动列表 · " + page.activeIds().length + " 个插件"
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
                        height: 44
                        text: "班级设置"
                        fontSize: 13
                    }

                    PButton {
                        width: (parent.width - 8) / 2
                        height: 44
                        text: "自启动插件列表"
                        fontSize: 13
                        onClicked: page.enterAutoMode()
                    }
                }
            }
        }

        // ══════════ 自启动面板（替换左侧内容）══════════
        Reveal {
            id: autoReveal
            index: 0
            anchors.fill: parent
            anchors.margins: 20
            enterX: -Theme.revealOffsetX
            enterY: 0
            visible: page.autoMode

            Column {
                anchors.fill: parent
                spacing: 10

                // 顶部：返回 + 当前执行的列表
                Row {
                    width: parent.width
                    spacing: 8

                    Item {
                        width: 24
                        height: 24
                        anchors.verticalCenter: parent.verticalCenter

                        Icon {
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            name: "chevronRight"
                            rotation: 180
                            strokeColor: Theme.textDim
                            strokeWidth: 2
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.leaveAutoMode()
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            text: "自启动 · " + ((page.autoCfg.list && page.autoCfg.list.name) || "未选择")
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: page.autoCfg.enabled ? "已开启" : "已关闭"
                            color: page.autoCfg.enabled ? Theme.textFaint : "#E08A3C"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                        }
                    }
                }

                // 中间：列表里的插件 + 启动情况
                ListView {
                    id: autoList
                    width: parent.width
                    height: parent.height - 160
                    clip: true
                    spacing: 6
                    boundsBehavior: Flickable.StopAtBounds
                    model: (page.autoCfg.list && page.autoCfg.list.plugins) ? page.autoCfg.list.plugins : []

                    delegate: Rectangle {
                        required property var modelData
                        required property int index

                        width: autoList.width
                        height: 46
                        radius: 7
                        color: Theme.surface
                        border.width: 1
                        border.color: Theme.border

                        property var info: page.pluginById(modelData)
                        property bool running: page.autoStatus[modelData] === true

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 9

                            Rectangle {
                                width: 28
                                height: 28
                                radius: 7
                                color: Theme.accentPale
                                anchors.verticalCenter: parent.verticalCenter

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    source: parent.parent.parent.info.iconUrl
                                    visible: parent.parent.parent.info.iconUrl !== ""
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: parent.parent.parent.info.iconUrl === ""
                                    text: String(parent.parent.parent.info.name).substring(0, 1)
                                    color: Theme.accent
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: parent.parent.info.name
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                            }
                        }

                        Row {
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 5

                            Rectangle {
                                width: 6
                                height: 6
                                radius: 3
                                anchors.verticalCenter: parent.verticalCenter
                                color: parent.parent.running ? Theme.ok : Theme.textFaint
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: parent.parent.running ? "已启动" : "未启动"
                                color: parent.parent.running ? Theme.ok : Theme.textFaint
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                            }
                        }
                    }
                }

                // 空列表提示
                Text {
                    width: parent.width
                    visible: !page.autoCfg.list || !page.autoCfg.list.plugins || page.autoCfg.list.plugins.length === 0
                    text: "这张列表还是空的，去设置里添加插件"
                    color: Theme.textFaint
                    horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }

                // 底部：自启动设置
                PButton {
                    width: parent.width
                    height: 38
                    highlight: true
                    text: "自启动设置"
                    icon: "settings"
                    fontSize: 13
                    onClicked: {
                        if (page.app && page.app.openAutostartSettings)
                            page.app.openAutostartSettings()
                    }
                }
            }
        }
    }

    // ══════════ 右下角：插件加载状态 ══════════
    // 每行一句话、最多四行；全部完成后只留一句「插件全部启动完成」。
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

    function activeIds() {
        return (autoCfg.list && autoCfg.list.plugins) ? autoCfg.list.plugins : []
    }

    function startLoading() {
        refreshAuto()
        loadLines = []
        allDone = false
        loadIndex = 0
        retried = false
        failedName = ""
        failedReason = ""

        // 空列表直接给出结果
        if (activeIds().length === 0) {
            loading = false
            allDone = true
            return
        }

        loading = true
        loadTick.restart()
    }

    function stepLoading() {
        var ids = activeIds()
        if (loadIndex >= ids.length) {
            loading = false
            loadTick.stop()
            loadLines = []
            allDone = true
            refreshAuto()
            return
        }

        var id = ids[loadIndex]
        var info = pluginById(id)

        // 已经在跑的插件直接跳过
        if (Plugins.isRunning(id)) {
            loadIndex += 1
            pushLoadLine(info.name + "（已在运行，跳过）", true)
            return
        }

        var ok = Plugins.runPlugin(id)
        if (!ok) {
            loading = false
            loadTick.stop()
            failedName = info.name
            failedReason = "进程没能起来：检查插件目录下的入口文件是否完整"
            failDialog.opened = true
            // 托盘模式下启动失败 → 把主窗口叫出来
            if (typeof Win !== "undefined" && Win !== null)
                Win.showMainWindow()
            return
        }

        loadIndex += 1
        pushLoadLine(info.name, true)
    }

    function retryLoading() {
        failDialog.opened = false
        retried = true
        loading = true
        loadTick.restart()
    }

    function skipLoading() {
        failDialog.opened = false
        pushLoadLine(failedName, false)
        loadIndex += 1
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