import QtQuick
import Launcher 1.0

/*!
    标题栏：左侧 Logo 与名称、居中标签、右侧窗口按钮。
    48px 高，蓝色渐变，和 PCL 的 PanTitle 同一角色。
*/
Rectangle {
    id: bar

    property int currentIndex: 0
    property bool maximized: false

    signal selected(int index)

    height: Theme.titleBarHeight
    // 横向渐变：两端 #106AC4，中间 #1378DC（按 PCL 截图逐像素取样）
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0.0; color: Theme.titleEdge }
        GradientStop { position: 0.5; color: Theme.titleCenter }
        GradientStop { position: 1.0; color: Theme.titleEdge }
    }

    readonly property int tabWidth: 104

    // 拖拽 / 双击最大化（放在最底层，不会挡住标签与按钮）
    MouseArea {
        anchors.fill: parent
        onPressed: Win.startSystemMove()
        onDoubleClicked: Win.toggleMaximize()
    }

    // ── 左：标识 ──────────────────────────────────────────────
    Row {
        anchors.left: parent.left
        anchors.leftMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 9

        Rectangle {
            width: 26
            height: 26
            radius: 7
            color: "#33FFFFFF"
            border.width: 1
            border.color: "#59FFFFFF"
            anchors.verticalCenter: parent.verticalCenter

            Text {
                anchors.centerIn: parent
                text: "课"
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
        }

        Text {
            text: "课堂助手"
            anchors.verticalCenter: parent.verticalCenter
            color: "#FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 15
            font.weight: Font.DemiBold
        }

        Text {
            text: "Launcher"
            anchors.verticalCenter: parent.verticalCenter
            color: "#FFFFFF"
            opacity: 0.55
            font.family: Theme.fontFamily
            font.pixelSize: 11
        }
    }

    // ── 中：标签 ──────────────────────────────────────────────
    Row {
        id: tabs
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        height: parent.height

        Repeater {
            model: [
                { label: "首页",   icon: "home" },
                { label: "插件",   icon: "plugin" },
                { label: "自动化", icon: "bolt" },
                { label: "更多",   icon: "settings" }
            ]

            delegate: TabButton {
                required property var modelData
                required property int index
                text: modelData.label
                icon: modelData.icon
                tabIndex: index
                active: bar.currentIndex === index
                onActivated: function (i) { bar.selected(i) }
            }
        }
    }

    // ── 右：窗口按钮 ──────────────────────────────────────────
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 7
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        WindowButton {
            kind: "min"
            anchors.verticalCenter: parent.verticalCenter
            onClicked: Win.minimize()
        }
        WindowButton {
            kind: "max"
            maximized: bar.maximized
            anchors.verticalCenter: parent.verticalCenter
            onClicked: Win.toggleMaximize()
        }
        WindowButton {
            kind: "close"
            anchors.verticalCenter: parent.verticalCenter
            onClicked: Win.closeWindow()
        }
    }
}
