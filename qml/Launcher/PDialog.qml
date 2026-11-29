import QtQuick
import Launcher 1.0

/*!
    模态对话框：标题 + 说明 + 两个按钮。
    用法：PDialog { id: d; opened: true; title: "..."; message: "..."
                    onPrimaryClicked: ... ; onSecondaryClicked: ... }
*/
Item {
    id: root

    property string title: "提示"
    property string message: ""
    property string primaryText: "确定"
    property string secondaryText: "取消"
    property bool opened: false

    signal primaryClicked()
    signal secondaryClicked()

    opacity: opened ? 1.0 : 0.0
    visible: opacity > 0
    z: 100

    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    // 遮罩：吞掉背景点击
    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.35

        MouseArea { anchors.fill: parent }
    }

    Rectangle {
        id: card
        width: 400
        anchors.centerIn: parent
        height: col.height + 44
        radius: Theme.radiusCard
        color: Theme.surface
        border.width: 1
        border.color: Theme.border
        scale: root.opened ? 1.0 : 0.96

        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Column {
            id: col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 22
            spacing: 14

            Text {
                width: parent.width
                text: root.title
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }

            Text {
                width: parent.width
                text: root.message
                color: Theme.textDim
                font.family: Theme.fontFamily
                font.pixelSize: 12
                lineHeight: 1.5
                wrapMode: Text.Wrap
            }

            Item {
                width: parent.width
                height: 34

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    PButton {
                        text: root.secondaryText
                        onClicked: root.secondaryClicked()
                    }
                    PButton {
                        text: root.primaryText
                        highlight: true
                        onClicked: root.primaryClicked()
                    }
                }
            }
        }
    }
}
