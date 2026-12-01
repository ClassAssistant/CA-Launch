import QtQuick
import Launcher 1.0

/*!
    关于页：背景图铺满，左侧二级导航（关于 / 开源许可）。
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
            aboutPop.restart()
            aboutTitle.play()
            aboutCard.play()
            scopeCard.play()
        } else if (subIndex === 1) {
            licensePop.restart()
            licenseTitle.play()
            licenseCard.play()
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

        Column {
            width: parent.width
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

            Reveal {
                id: aboutCard
                index: 1
                width: parent.width
                height: 132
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
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6
                            Text {
                                text: "课堂助手启动器"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 18
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: "v0.3.0 · 界面骨架（无功能）"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                            }
                            Text {
                                text: "PySide6 + QML · 界面参考 PCL2 的布局与动效"
                                color: Theme.textFaint
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                            }
                        }
                    }
                }
            }

            Reveal {
                id: scopeCard
                index: 2
                width: parent.width
                height: 108
                enterX: 0
                enterY: Theme.revealOffsetY

                PCard {
                    anchors.fill: parent
                    padding: 18

                    Column {
                        width: parent.width
                        spacing: 10

                        Text {
                            text: "这一版的范围"
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        Text {
                            width: parent.width
                            text: "只做窗口与页面：无边框窗口、顶部标签、左侧二级导航、首页启动面板。插件市场、MSP 管理、自动化编辑里的内容都是占位，按钮不接任何逻辑。"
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

        Column {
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
                height: 132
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
                            text: "第三方组件：PySide6（LGPLv3）、Qt 6（LGPLv3）。背景占位图由 tools/make_background.py 程序生成。"
                            color: Theme.textFaint
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            lineHeight: 1.5
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }

            Item { width: 1; height: 1 }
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

        Column {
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