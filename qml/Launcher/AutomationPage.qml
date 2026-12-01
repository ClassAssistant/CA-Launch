import QtQuick
import QtWebEngine
import Launcher 1.0

/*!
    自动化页：背景图铺满，左侧二级导航（MSP 管理 / 自动化编辑）。
*/
Item {
    id: page

    property var app: null
    property bool active: false
    property int subIndex: 0

    // MSP 可视化的状态。
    // 注意：模块里的组件在**绑定**中读上下文属性会拿到 null（解析被提前缓存了），
    // 所以统一在函数里读，写进这几个本地属性，界面再绑本地属性。
    property bool mspReady: false
    property string mspUrl: ""
    property string mspStatus: "未启动"

    function syncMsp() {
        if (typeof MspGraph === "undefined" || MspGraph === null)
            return
        if (mspReady !== MspGraph.ready)
            mspReady = MspGraph.ready
        if (mspUrl !== MspGraph.url)
            mspUrl = MspGraph.url
        if (mspStatus !== MspGraph.status)
            mspStatus = MspGraph.status
    }

    // 切到这一个子页时强制让网页重新拉一次节点表。
    // 原因：网页自己每 5 秒轮询一次，但只在 document 可见时跑；而且启动器刚打开时
    // 插件往往还没注册完，页面若停在首帧就会显示"没有节点"的旧快照。
    function refreshGraph() {
        if (!mspReady)
            return
        graphView.runJavaScript(
            "(function(){var b=document.getElementById('refreshBtn');if(b)b.click();})()")
    }

    Timer {
        id: refreshDelay
        interval: 1200
        repeat: false
        onTriggered: page.refreshGraph()
    }

    Timer {
        interval: 500
        repeat: true
        running: page.active
        onTriggered: page.syncMsp()
    }

    // 切页签时左栏和内容一起入场；只是切左侧标签时，左栏不动，只有右侧弹入
    onActiveChanged: if (active) { replaySidebar(); replayContent(); syncMsp(); page.scheduleRefresh() }
    onSubIndexChanged: { replayContent(); page.scheduleRefresh() }
    onMspReadyChanged: if (mspReady) page.scheduleRefresh()
    Component.onCompleted: { replaySidebar(); replayContent(); syncMsp() }

    function scheduleRefresh() {
        if (mspReady && subIndex === 0)
            refreshDelay.restart()
    }

    function replaySidebar() {
        sidebar.replay()
    }

    function replayContent() {
        if (subIndex === 0) {
            mspPop.restart()
            graphReveal.play()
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

    // ══════════ MSP 管理（嵌入 msp-graph 节点图）══════════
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

        Item {
            id: mspHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 40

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
                    text: page.mspReady ? "节点网络 · 本机发现（只读）" : page.mspStatus
                    color: Theme.textOnDarkDim
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                PButton {
                    text: "重新扫描"
                    icon: "network"
                    onClicked: MspGraph.restart()
                }
            }
        }

        Reveal {
            id: graphReveal
            index: 0
            anchors.top: mspHeader.bottom
            anchors.topMargin: 12
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            enterX: 0
            enterY: Theme.revealOffsetY

            // 圆角用窗口同一套 SDF 着色器裁：WebEngineView 不吃父级 clip，
            // 只能把整块内容先渲进 layer，再用遮罩把四角切出弧线。
            Item {
                id: graphFrame
                anchors.fill: parent
                layer.enabled: true
                layer.effect: ShaderEffect {
                    fragmentShader: Qt.resolvedUrl("roundmask.frag.qsb")
                    property real cardWidth: graphFrame.width
                    property real cardHeight: graphFrame.height
                    property real cornerRadius: 12
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 12
                    color: "#FFFFFF"
                }

                WebEngineView {
                    id: graphView
                    objectName: "graphView"
                    anchors.fill: parent
                    visible: page.mspReady
                    url: page.mspReady ? page.mspUrl : "about:blank"
                    backgroundColor: "#FFFFFF"

                    // 嵌入时藏掉网页品牌栏、压一压顶栏留白
                    onLoadingChanged: function (request) {
                        if (request.status === WebEngineView.LoadSucceededStatus) {
                            graphView.runJavaScript(
                                "var css=document.createElement('style');" +
                                "css.id='launcher-embed';" +
                                "css.textContent=" +
                                "  '.brand{display:none!important}' +" +
                                "  '.topbar{padding-top:8px!important;padding-bottom:8px!important}';" +
                                "document.head.appendChild(css);")
                        }
                    }
                }

                // 服务还没起来时的占位
                Column {
                    anchors.centerIn: parent
                    width: Math.min(420, graphFrame.width - 80)
                    spacing: 10
                    visible: !page.mspReady

                    Icon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 26
                        height: 26
                        name: "network"
                        strokeColor: Theme.accent
                        strokeWidth: 1.6
                    }

                    Text {
                        width: parent.width
                        text: "正在启动节点图…"
                        color: Theme.text
                        horizontalAlignment: Text.AlignHCenter
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    Text {
                        width: parent.width
                        text: page.mspStatus
                        color: Theme.textFaint
                        horizontalAlignment: Text.AlignHCenter
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        wrapMode: Text.Wrap
                    }

                    Item { width: 1; height: 4 }

                    PButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "重试"
                        ghost: true
                        height: 30
                        onClicked: MspGraph.restart()
                    }
                }
            }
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
