import QtQuick
import Launcher 1.0

/*!
    线性图标，24×24 设计网格，Canvas 绘制，不依赖字体或图片资源。
*/
Item {
    id: root

    property string name: "home"
    property color strokeColor: Theme.text
    property real strokeWidth: 1.7

    implicitWidth: 18
    implicitHeight: 18

    onNameChanged: canvas.requestPaint()
    onStrokeColorChanged: canvas.requestPaint()
    onStrokeWidthChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var s = Math.min(width, height) / 24
            if (s <= 0)
                return
            ctx.save()
            ctx.scale(s, s)
            ctx.translate((width / s - 24) / 2, (height / s - 24) / 2)
            ctx.strokeStyle = root.strokeColor
            ctx.fillStyle = root.strokeColor
            ctx.lineWidth = root.strokeWidth / s
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            root.draw(ctx, root.name)
            ctx.restore()
        }
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
    }

    function rr(ctx, x, y, w, h, r) {
        ctx.beginPath()
        ctx.moveTo(x + r, y)
        ctx.lineTo(x + w - r, y)
        ctx.quadraticCurveTo(x + w, y, x + w, y + r)
        ctx.lineTo(x + w, y + h - r)
        ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h)
        ctx.lineTo(x + r, y + h)
        ctx.quadraticCurveTo(x, y + h, x, y + h - r)
        ctx.lineTo(x, y + r)
        ctx.quadraticCurveTo(x, y, x + r, y)
        ctx.closePath()
    }

    function draw(ctx, n) {
        switch (n) {
        case "home":
            ctx.beginPath()
            ctx.moveTo(3.6, 11.2); ctx.lineTo(12, 4.2); ctx.lineTo(20.4, 11.2)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(5.9, 9.9); ctx.lineTo(5.9, 19.6)
            ctx.lineTo(18.1, 19.6); ctx.lineTo(18.1, 9.9)
            ctx.stroke()
            break

        case "plugin":                       // 拼图块
            ctx.beginPath()
            ctx.moveTo(5.5, 9.2)
            ctx.lineTo(5.5, 6.2)
            ctx.quadraticCurveTo(5.5, 4.4, 7.3, 4.4)
            ctx.lineTo(10.2, 4.4)
            ctx.lineTo(10.2, 6.6)
            ctx.quadraticCurveTo(10.2, 9.4, 12.0, 9.4)
            ctx.quadraticCurveTo(13.8, 9.4, 13.8, 6.6)
            ctx.lineTo(13.8, 4.4)
            ctx.lineTo(16.7, 4.4)
            ctx.quadraticCurveTo(18.5, 4.4, 18.5, 6.2)
            ctx.lineTo(18.5, 9.2)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(5.5, 9.2)
            ctx.lineTo(5.5, 17.8)
            ctx.quadraticCurveTo(5.5, 19.6, 7.3, 19.6)
            ctx.lineTo(16.7, 19.6)
            ctx.quadraticCurveTo(18.5, 19.6, 18.5, 17.8)
            ctx.lineTo(18.5, 9.2)
            ctx.stroke()
            break

        case "bolt":                         // 自动化
            ctx.beginPath()
            ctx.moveTo(13.2, 3.4)
            ctx.lineTo(6.6, 13.2)
            ctx.lineTo(11.2, 13.2)
            ctx.lineTo(10.2, 20.6)
            ctx.lineTo(17.2, 10.4)
            ctx.lineTo(12.4, 10.4)
            ctx.closePath()
            ctx.stroke()
            break

        case "info":
            ctx.beginPath(); ctx.arc(12, 12, 8.3, 0, Math.PI * 2); ctx.stroke()
            ctx.beginPath(); ctx.moveTo(12, 11.1); ctx.lineTo(12, 16.6); ctx.stroke()
            ctx.beginPath(); ctx.arc(12, 7.7, 1.05, 0, Math.PI * 2); ctx.fill()
            break

        case "play":
            ctx.beginPath()
            ctx.moveTo(8.4, 5.4); ctx.lineTo(18.6, 12); ctx.lineTo(8.4, 18.6)
            ctx.closePath(); ctx.stroke()
            break

        case "market":                       // 商店 / 市场
            ctx.beginPath()
            ctx.moveTo(5.4, 8.4)
            ctx.lineTo(18.6, 8.4)
            ctx.lineTo(17.6, 19.4)
            ctx.quadraticCurveTo(17.5, 20.2, 16.7, 20.2)
            ctx.lineTo(7.3, 20.2)
            ctx.quadraticCurveTo(6.5, 20.2, 6.4, 19.4)
            ctx.closePath()
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(9.2, 8.4)
            ctx.lineTo(9.2, 6.6)
            ctx.quadraticCurveTo(9.2, 3.8, 12, 3.8)
            ctx.quadraticCurveTo(14.8, 3.8, 14.8, 6.6)
            ctx.lineTo(14.8, 8.4)
            ctx.stroke()
            break

        case "network":                      // MSP 节点
            ctx.beginPath(); ctx.arc(12, 5.4, 2.4, 0, Math.PI * 2); ctx.stroke()
            ctx.beginPath(); ctx.arc(5.6, 17.4, 2.4, 0, Math.PI * 2); ctx.stroke()
            ctx.beginPath(); ctx.arc(18.4, 17.4, 2.4, 0, Math.PI * 2); ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(10.7, 7.5); ctx.lineTo(6.9, 15.2)
            ctx.moveTo(13.3, 7.5); ctx.lineTo(17.1, 15.2)
            ctx.moveTo(8.0, 17.4); ctx.lineTo(16.0, 17.4)
            ctx.stroke()
            break

        case "edit":
            ctx.beginPath()
            ctx.moveTo(16.6, 4.4)
            ctx.lineTo(19.6, 7.4)
            ctx.lineTo(9.2, 17.8)
            ctx.lineTo(4.6, 19.4)
            ctx.lineTo(6.2, 14.8)
            ctx.closePath()
            ctx.stroke()
            break

        case "search":
            ctx.beginPath(); ctx.arc(10.8, 10.8, 6.4, 0, Math.PI * 2); ctx.stroke()
            ctx.beginPath(); ctx.moveTo(15.6, 15.6); ctx.lineTo(20.0, 20.0); ctx.stroke()
            break

        case "settings":
            ctx.beginPath(); ctx.moveTo(3.8, 8);  ctx.lineTo(20.2, 8);  ctx.stroke()
            ctx.beginPath(); ctx.arc(9.0, 8, 2.4, 0, Math.PI * 2); ctx.stroke()
            ctx.beginPath(); ctx.moveTo(3.8, 16); ctx.lineTo(20.2, 16); ctx.stroke()
            ctx.beginPath(); ctx.arc(15.4, 16, 2.4, 0, Math.PI * 2); ctx.stroke()
            break

        case "check":
            ctx.beginPath()
            ctx.moveTo(5.2, 12.4); ctx.lineTo(9.9, 17.0); ctx.lineTo(18.9, 6.7)
            ctx.stroke()
            break

        case "chevronRight":
            ctx.beginPath()
            ctx.moveTo(9.6, 5.4); ctx.lineTo(16.0, 12); ctx.lineTo(9.6, 18.6)
            ctx.stroke()
            break

        case "chevronDown":
            ctx.beginPath()
            ctx.moveTo(6.0, 9.4); ctx.lineTo(12.0, 15.4); ctx.lineTo(18.0, 9.4)
            ctx.stroke()
            break

        case "close":
            ctx.beginPath()
            ctx.moveTo(6.5, 6.5); ctx.lineTo(17.5, 17.5)
            ctx.moveTo(17.5, 6.5); ctx.lineTo(6.5, 17.5)
            ctx.stroke()
            break

        case "min":
            ctx.beginPath(); ctx.moveTo(6.2, 12); ctx.lineTo(17.8, 12); ctx.stroke()
            break

        case "max":
            ctx.beginPath()
            ctx.rect(6.6, 6.6, 10.8, 10.8)
            ctx.stroke()
            break

        case "restore":
            ctx.beginPath()
            ctx.rect(6.0, 8.6, 9.0, 9.0)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(9.2, 8.6); ctx.lineTo(9.2, 6.0); ctx.lineTo(18.0, 6.0); ctx.lineTo(18.0, 14.8)
            ctx.lineTo(15.0, 14.8)
            ctx.stroke()
            break

        default:
            ctx.beginPath(); ctx.arc(12, 12, 8.3, 0, Math.PI * 2); ctx.stroke()
        }
    }
}
