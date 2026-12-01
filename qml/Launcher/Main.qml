import QtQuick
import Launcher 1.0

/*!
    主窗口：无边框 + 10px 阴影边距 + 8px 圆角，
    顶部是蓝色标题栏（48px，标签居中），下面是四个页面（淡入淡出切换）。
*/
Window {
    id: win

    property int currentIndex: 0

    readonly property bool maxed: visibility === Window.Maximized

    visible: true
    width: 1120
    height: 720
    minimumWidth: 900
    minimumHeight: 600
    title: "课堂助手"
    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"

    // 首页「自启动设置」→ 插件页的自启动子页
    function openAutostartSettings() {
        win.goTo(1)
        pluginPage.subIndex = 2
        pluginPage.replaySidebar()
    }

    function goTo(i) {
        if (i === currentIndex)
            return
        currentIndex = i
    }

    // ── 投影（窗口比内容大 10px，四周露出阴影）──────────────────
    Rectangle {
        anchors.fill: card
        anchors.margins: -7
        radius: card.radius + 7
        antialiasing: true
        color: "#0D0B1B33"
        visible: !win.maxed
    }

    Rectangle {
        anchors.fill: card
        anchors.margins: -3
        radius: card.radius + 3
        antialiasing: true
        color: "#1C0B1B33"
        visible: !win.maxed
    }

    // ── 窗体 ──────────────────────────────────────────────────
    Rectangle {
        id: card
        anchors.fill: parent
        anchors.margins: win.maxed ? 0 : Theme.shadowMargin
        radius: win.maxed ? 0 : Theme.radiusWindow
        color: Theme.windowBg
        clip: true

        // Qt Quick 的 clip 只做矩形裁剪：标题栏、背景图这些子项会把卡片的圆角盖成直角，
        // 所以把整棵子树渲染到 FBO，再用圆角矩形的距离场（SDF）裁一次。
        // 着色器在 qml/Launcher/roundmask.frag（qsb 编译为 .qsb），
        // 边缘走 1px 的 smoothstep，得到和 WPF 圆角裁切同级别的平滑弧线。
        layer.enabled: true
        layer.effect: ShaderEffect {
            fragmentShader: Qt.resolvedUrl("roundmask.frag.qsb")
            property real cardWidth: card.width
            property real cardHeight: card.height
            property real cornerRadius: card.radius
        }

        Behavior on radius { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

        TopBar {
            id: topBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            currentIndex: win.currentIndex
            maximized: win.maxed
            onSelected: function (i) { win.goTo(i) }
        }

        // ── 页面 ──────────────────────────────────────────────
        Item {
            id: contentHost
            anchors.top: topBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom

HomePage {
                id: homePage
                app: win
                anchors.fill: parent
                active: win.currentIndex === 0
                opacity: win.currentIndex === 0 ? 1 : 0
                visible: win.currentIndex === 0 || opacity > 0
                enabled: win.currentIndex === 0
                z: win.currentIndex === 0 ? 2 : 1
                Behavior on opacity {
                    NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                }
            }

PluginPage {
                id: pluginPage
                app: win
                anchors.fill: parent
                active: win.currentIndex === 1
                opacity: win.currentIndex === 1 ? 1 : 0
                visible: win.currentIndex === 1 || opacity > 0
                enabled: win.currentIndex === 1
                z: win.currentIndex === 1 ? 2 : 1
                Behavior on opacity {
                    NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                }
            }

AutomationPage {
                anchors.fill: parent
                active: win.currentIndex === 2
                opacity: win.currentIndex === 2 ? 1 : 0
                visible: win.currentIndex === 2 || opacity > 0
                enabled: win.currentIndex === 2
                z: win.currentIndex === 2 ? 2 : 1
                Behavior on opacity {
                    NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                }
            }

AboutPage {
                anchors.fill: parent
                active: win.currentIndex === 3
                opacity: win.currentIndex === 3 ? 1 : 0
                visible: win.currentIndex === 3 || opacity > 0
                enabled: win.currentIndex === 3
                z: win.currentIndex === 3 ? 2 : 1
                Behavior on opacity {
                    NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                }
            }
        }

        // ── 四边四角缩放 ──────────────────────────────────────
        MouseArea {
            width: 6; height: 6
            anchors.left: parent.left; anchors.top: parent.top
            enabled: !win.maxed
            cursorShape: Qt.SizeFDiagCursor
            onPressed: Win.startSystemResize("top-left")
        }
        MouseArea {
            width: 6; height: 6
            anchors.right: parent.right; anchors.top: parent.top
            enabled: !win.maxed
            cursorShape: Qt.SizeBDiagCursor
            onPressed: Win.startSystemResize("top-right")
        }
        MouseArea {
            width: 6; height: 6
            anchors.left: parent.left; anchors.bottom: parent.bottom
            enabled: !win.maxed
            cursorShape: Qt.SizeBDiagCursor
            onPressed: Win.startSystemResize("bottom-left")
        }
        MouseArea {
            width: 6; height: 6
            anchors.right: parent.right; anchors.bottom: parent.bottom
            enabled: !win.maxed
            cursorShape: Qt.SizeFDiagCursor
            onPressed: Win.startSystemResize("bottom-right")
        }
        MouseArea {
            width: 5; height: parent.height - 12
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
            enabled: !win.maxed
            cursorShape: Qt.SizeHorCursor
            onPressed: Win.startSystemResize("left")
        }
        MouseArea {
            width: 5; height: parent.height - 12
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            enabled: !win.maxed
            cursorShape: Qt.SizeHorCursor
            onPressed: Win.startSystemResize("right")
        }
        MouseArea {
            width: parent.width - 12; height: 5
            anchors.top: parent.top; anchors.horizontalCenter: parent.horizontalCenter
            enabled: !win.maxed
            cursorShape: Qt.SizeVerCursor
            onPressed: Win.startSystemResize("top")
        }
        MouseArea {
            width: parent.width - 12; height: 5
            anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter
            enabled: !win.maxed
            cursorShape: Qt.SizeVerCursor
            onPressed: Win.startSystemResize("bottom")
        }
    }

    Component.onCompleted: {
        if (typeof Runtime !== "undefined" && Runtime && Runtime.page > 0)
            win.goTo(Runtime.page)
    }
}