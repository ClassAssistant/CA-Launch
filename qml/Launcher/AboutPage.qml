import QtQuick
import Launcher 1.0

/*!
    关于页：背景图铺满，左侧二级导航（关于 / 开源许可 / 启动器的设置）。
*/
Item {
    id: page

    property var app: null
    property bool active: false
    property int subIndex: 0

    // 运行环境信息。模块里的组件在绑定中读上下文属性会拿到 null，
    // 所以统一在函数里读，写进本地属性，界面再绑本地属性。
    property string launcherVersion: "1.0.0"
    property string qtVersion: ""
    property string pythonVersion: ""
    property string appDir: ""
    property string logDir: ""
    property int pluginCount: 0

    function syncRuntime() {
        if (typeof Runtime === "undefined" || Runtime === null)
            return
        if (launcherVersion !== Runtime.version)
            launcherVersion = Runtime.version
        if (qtVersion !== Runtime.qtVersion)
            qtVersion = Runtime.qtVersion
        if (pythonVersion !== Runtime.pythonVersion)
            pythonVersion = Runtime.pythonVersion
        if (appDir !== Runtime.appDir)
            appDir = Runtime.appDir
        if (logDir !== Runtime.logDir)
            logDir = Runtime.logDir
    }

    function syncPlugins() {
        if (typeof Plugins === "undefined" || Plugins === null)
            return
        try {
            var list = JSON.parse(Plugins.listJson)
            pluginCount = Array.isArray(list) ? list.length : 0
        } catch (e) {
            pluginCount = 0
        }
    }

    // 切页签时左栏和内容一起入场；只是切左侧标签时，左栏不动，只有右侧弹入
    onActiveChanged: if (active) {
        replaySidebar()
        replayContent()
        syncRuntime()
        syncPlugins()
    }
    onSubIndexChanged: replayContent()
    Component.onCompleted: {
        replaySidebar()
        replayContent()
        syncRuntime()
        syncPlugins()
    }

    function replaySidebar() {
        sidebar.replay()
    }

    function replayContent() {
        if (subIndex === 0) {
            aboutPop.restart()
            aboutTitle.play()
            aboutCard.play()
            featureCard.play()
            linkCard.play()
            envCard.play()
        } else if (subIndex === 1) {
            licensePop.restart()
            licenseTitle.play()
            licenseCard.play()
            thirdPartyCard.play()
            assetCard.play()
        } else {
            settingsPop.restart()
            settingsTitle.play()
            bootCard.play()
            trayCard.play()
        }
    }

    // 右侧内容整体轻微"弹出"
    SequentialAnimation {
        id: aboutPop
        NumberAnimation {
            target: aboutPane; property: "scale"; from: 0.988; to: 1.0
            duration: 200; easing.type: Easing.OutCubic
        }
    }

    SequentialAnimation {
        id: licensePop
        NumberAnimation {
            target: licensePane; property: "scale"; from: 0.988; to: 1.0
            duration: 200; easing.type: Easing.OutCubic
        }
    }

    SequentialAnimation {
        id: settingsPop
        NumberAnimation {
            target: settingsPane; property: "scale"; from: 0.988; to: 1.0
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
            { label: "关于",         icon: "info" },
            { label: "开源许可",     icon: "plugin" },
            { label: "启动器的设置", icon: "settings" }
        ]
        currentIndex: page.subIndex
        onSelected: function (i) { page.subIndex = i }
    }

    // ══════════ 关于 ══════════
    Item {
        id: aboutPane
        anchors.left: sidebar.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: 18
        opacity: page.subIndex === 0 ? 1 : 0
        visible: opacity > 0
        z: page.subIndex === 0 ? 2 : 1
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Flickable {
            id: aboutFlick
            anchors.fill: parent
            clip: true
            contentWidth: width
            contentHeight: aboutColumn.height
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            Column {
                id: aboutColumn
                width: aboutFlick.width
                spacing: 12

                Reveal {
                    id: aboutTitle
                    index: 0
                    width: parent.width
                    height: 24
                    enterX: 0
                    enterY: Theme.revealOffsetY

                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        text: "关于"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                    }
                }

                // ── 程序信息 ─────────────────────────────
                Reveal {
                    id: aboutCard
                    index: 1
                    width: parent.width
                    height: 136
                    enterX: 0
                    enterY: Theme.revealOffsetY

                    PCard {
                        anchors.fill: parent
                        padding: 20

                        Row {
                            anchors.fill: parent
                            spacing: 16

                            Rectangle {
                                width: 58
                                height: 58
                                radius: 14
                                anchors.verticalCenter: parent.verticalCenter
                                gradient: Gradient {
                                    GradientStop { position: 0; color: Theme.accentLight }
                                    GradientStop { position: 1; color: Theme.accentDark }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: "课"
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 26
                                    font.weight: Font.DemiBold
                                }
                            }

                            Column {
                                width: parent.width - 74
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 5

                                Text {
                                    text: "课堂助手启动器"
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 18
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: "v" + page.launcherVersion + " · 插件化桌面启动器"
                                    color: Theme.textDim
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                }
                                Text {
                                    text: "PySide6 + QML · 界面布局与动效参考 PCL2"
                                    color: Theme.textFaint
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                }
                                Item {
                                    width: 1; height: 2
                                }
                                Text {
                                    text: "github.com/ClassAssistant/CA-Launch"
                                    color: Theme.accent
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.underline: repoArea.containsMouse

                                    MouseArea {
                                        id: repoArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Qt.openUrlExternally(
                                            "https://github.com/ClassAssistant/CA-Launch")
                                    }
                                }
                            }
                        }
                    }
                }

                // ── 它能做什么 ───────────────────────────
                Reveal {
                    id: featureCard
                    index: 2
                    width: parent.width
                    height: 208
                    enterX: 0
                    enterY: Theme.revealOffsetY

                    PCard {
                        anchors.fill: parent
                        padding: 18

                        Column {
                            width: parent.width
                            spacing: 8

                            Text {
                                text: "它能做什么"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }

                            Text {
                                width: parent.width
                                text: "· 插件管理：一键启动、自启动清单、启用/停用；设置页支持 HTML 页和插件自己的原生窗口"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                lineHeight: 1.45
                                wrapMode: Text.Wrap
                            }
                            Text {
                                width: parent.width
                                text: "· 插件市场：主源 Cloudflare R2，Gitee 做镜像；下载后校验 sha256 再解压，支持更新"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                lineHeight: 1.45
                                wrapMode: Text.Wrap
                            }
                            Text {
                                width: parent.width
                                text: "· MSP 节点：插件可以把自己挂成节点，对外提供工具、广播信号；这里能看图、看每个节点的能力清单"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                lineHeight: 1.45
                                wrapMode: Text.Wrap
                            }
                            Text {
                                width: parent.width
                                text: "· 日志：按天写 log/launcher_日期.log，插件启停、市场、可视化、QML 报错都收在里面"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                lineHeight: 1.45
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }

                // ── 项目与链接 ───────────────────────────
                Reveal {
                    id: linkCard
                    index: 3
                    width: parent.width
                    height: 168
                    enterX: 0
                    enterY: Theme.revealOffsetY

                    PCard {
                        anchors.fill: parent
                        padding: 18

                        Column {
                            width: parent.width
                            spacing: 9

                            Text {
                                text: "项目与链接"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }

                            Text {
                                width: parent.width
                                text: "启动器：github.com/ClassAssistant/CA-Launch"
                                color: Theme.accent
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                elide: Text.ElideRight
                                font.underline: launchRepoArea.containsMouse

                                MouseArea {
                                    id: launchRepoArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.openUrlExternally(
                                        "https://github.com/ClassAssistant/CA-Launch")
                                }
                            }
                            Text {
                                width: parent.width
                                text: "电子课表：github.com/ClassAssistant/Schedule4.0"
                                color: Theme.accent
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                elide: Text.ElideRight
                                font.underline: scheduleRepoArea.containsMouse

                                MouseArea {
                                    id: scheduleRepoArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.openUrlExternally(
                                        "https://github.com/ClassAssistant/Schedule4.0")
                                }
                            }
                            Text {
                                width: parent.width
                                text: "插件市场：dl.raspiserve.top（索引 index/marketplace.json）"
                                color: Theme.accent
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                elide: Text.ElideRight
                                font.underline: marketArea.containsMouse

                                MouseArea {
                                    id: marketArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.openUrlExternally(
                                        "https://dl.raspiserve.top/index/marketplace.json")
                                }
                            }
                        }
                    }
                }

                // ── 运行环境 ─────────────────────────────
                Reveal {
                    id: envCard
                    index: 4
                    width: parent.width
                    height: 132
                    enterX: 0
                    enterY: Theme.revealOffsetY

                    PCard {
                        anchors.fill: parent
                        padding: 18

                        Column {
                            width: parent.width
                            spacing: 7

                            Text {
                                text: "运行环境"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                            Text {
                                width: parent.width
                                text: "Qt " + page.qtVersion + "  ·  Python " + page.pythonVersion
                                      + "  ·  已装插件 " + page.pluginCount + " 个"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }
                            Text {
                                width: parent.width
                                text: "程序目录：" + page.appDir
                                color: Theme.textFaint
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                elide: Text.ElideMiddle
                            }
                            Text {
                                width: parent.width
                                text: "日志目录：" + page.logDir
                                color: Theme.textFaint
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                elide: Text.ElideMiddle
                            }
                        }
                    }
                }

                Item { width: 1; height: 1 }
            }
        }
    }

    // ══════════ 开源许可 ══════════
    Item {
        id: licensePane
        anchors.left: sidebar.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: 18
        opacity: page.subIndex === 1 ? 1 : 0
        visible: opacity > 0
        z: page.subIndex === 1 ? 2 : 1
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Flickable {
            anchors.fill: parent
            clip: true
            contentWidth: width
            contentHeight: licenseColumn.height
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            Column {
                id: licenseColumn
                width: parent.width
                spacing: 12

                Reveal {
                    id: licenseTitle
                    index: 0
                    width: parent.width
                    height: 24
                    enterX: 0
                    enterY: Theme.revealOffsetY

                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        text: "开源许可"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                    }
                }

                Reveal {
                    id: licenseCard
                    index: 1
                    width: parent.width
                    height: 150
                    enterX: 0
                    enterY: Theme.revealOffsetY

                    PCard {
                        anchors.fill: parent
                        padding: 18

                        Column {
                            width: parent.width
                            spacing: 10

                            Text {
                                text: "本程序"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                            Text {
                                width: parent.width
                                text: "界面为本项目独立实现，未使用 PCL2 的图片、图标或字体资源。标题栏渐变色按 PCL 截图取样，其余配色参考其公开的颜色表。"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                lineHeight: 1.5
                                wrapMode: Text.Wrap
                            }
                            Text {
                                width: parent.width
                                text: "项目以 MIT 许可开源，见仓库根目录的 LICENSE。"
                                color: Theme.textFaint
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                lineHeight: 1.5
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }

                Reveal {
                    id: thirdPartyCard
                    index: 2
                    width: parent.width
                    height: 176
                    enterX: 0
                    enterY: Theme.revealOffsetY

                    PCard {
                        anchors.fill: parent
                        padding: 18

                        Column {
                            width: parent.width
                            spacing: 8

                            Text {
                                text: "第三方组件"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                            Text {
                                width: parent.width
                                text: "· PySide6 / Qt 6 —— LGPLv3，Qt for Python 官方绑定"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }
                            Text {
                                width: parent.width
                                text: "· msp-py —— MSP 节点协议的 Python 实现（可选依赖，缺失时插件照常运行）"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }
                            Text {
                                width: parent.width
                                text: "· msp-graph —— 节点网络可视化（tools/mspgraph，按上游许可使用，不修改源码）"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }
                            Text {
                                width: parent.width
                                text: "· Cloudflare Workers / R2 —— 插件市场的上传服务与对象存储"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }

                Reveal {
                    id: assetCard
                    index: 3
                    width: parent.width
                    height: 128
                    enterX: 0
                    enterY: Theme.revealOffsetY

                    PCard {
                        anchors.fill: parent
                        padding: 18

                        Column {
                            width: parent.width
                            spacing: 8

                            Text {
                                text: "字体与素材"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                            Text {
                                width: parent.width
                                text: "界面字体使用系统自带的 Microsoft YaHei / Consolas，不随程序分发。图标为项目内自绘 SVG；背景图由 tools/make_background.py 生成。"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                lineHeight: 1.5
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }

                Item { width: 1; height: 1 }
            }
        }
    }

    // ══════════ 启动器的设置 ══════════
    Item {
        id: settingsPane
        anchors.left: sidebar.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: 18
        opacity: page.subIndex === 2 ? 1 : 0
        visible: opacity > 0
        z: page.subIndex === 2 ? 2 : 1
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Flickable {
            anchors.fill: parent
            clip: true
            contentWidth: width
            contentHeight: settingsColumn.height
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            Column {
                id: settingsColumn
                width: parent.width
                spacing: 12

                Reveal {
                    id: settingsTitle
                    index: 0
                    width: parent.width
                    height: 24
                    enterX: 0
                    enterY: Theme.revealOffsetY

                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        text: "启动器的设置"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                    }
                }

                // ── 开机自启动 ──────────────────────────────
                Reveal {
                    id: bootCard
                    index: 1
                    width: parent.width
                    height: 104
                    enterX: 0
                    enterY: Theme.revealOffsetY

                    PCard {
                        anchors.fill: parent
                        padding: 18

                        Column {
                            width: parent.width
                            spacing: 8

                            Item {
                                width: parent.width
                                height: 24

                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "开机自启动"
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }

                                Switch {
                                    id: bootSwitch
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    checked: false
                                    Component.onCompleted: checked = AppSettings.autoStart
                                    onToggled: {
                                        if (!AppSettings.setAutoStart(checked))
                                            checked = AppSettings.autoStart
                                    }
                                }
                            }

                            Text {
                                width: parent.width
                                text: "登录 Windows 后自动打开课堂助手。写的是当前用户的启动项，不需要管理员权限。"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                lineHeight: 1.5
                                wrapMode: Text.Wrap
                            }

                            Text {
                                width: parent.width
                                text: ""
                                Component.onCompleted: text = AppSettings.autoStartCommand
                                color: Theme.textFaint
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                elide: Text.ElideMiddle
                            }
                        }
                    }
                }

                // ── 启动后进托盘 ────────────────────────────
                Reveal {
                    id: trayCard
                    index: 2
                    width: parent.width
                    height: 168
                    enterX: 0
                    enterY: Theme.revealOffsetY

                    PCard {
                        anchors.fill: parent
                        padding: 18

                        Column {
                            width: parent.width
                            spacing: 8

                            Item {
                                width: parent.width
                                height: 24

                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "启动后直接进托盘"
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }

                                Switch {
                                    id: traySwitch
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    checked: false
                                    Component.onCompleted: checked = AppSettings.startToTray
                                    onToggled: AppSettings.setStartToTray(checked)
                                }
                            }

                            Text {
                                width: parent.width
                                text: "打开启动器时，如果「自启动插件列表」里确实有插件，就把窗口收进右下角托盘，只把插件拉起来。"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                lineHeight: 1.5
                                wrapMode: Text.Wrap
                            }

                            Text {
                                width: parent.width
                                text: "下面任一情况仍然会正常显示窗口：\n· 关掉了插件自启动\n· 自启动清单是空的\n· 有插件启动失败"
                                color: Theme.textFaint
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                lineHeight: 1.6
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }

                Item { width: 1; height: 1 }
            }
        }
    }
}
