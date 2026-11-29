"""生成班级图片占位图（首页左栏中间那张）。

程序绘制、四角透明圆角，随时可以把 assets/class.png 换成真实班级照片。

用法：.venv\\Scripts\\python.exe tools\\make_class_image.py
"""
from __future__ import annotations

import os
import random
import sys

from PySide6.QtCore import QPointF, QRectF, Qt
from PySide6.QtGui import (
    QColor,
    QGuiApplication,
    QImage,
    QLinearGradient,
    QPainter,
    QPainterPath,
)

SIZE = 480
RADIUS = 44          # 显示时约 116px，按比例缩放后约 10px 圆角


def main() -> int:
    app = QGuiApplication(sys.argv[:1])  # noqa: F841

    img = QImage(SIZE, SIZE, QImage.Format_ARGB32)
    img.fill(Qt.transparent)

    p = QPainter(img)
    p.setRenderHint(QPainter.Antialiasing, True)

    # 圆角裁剪（画完之后四角是透明的）
    clip = QPainterPath()
    clip.addRoundedRect(QRectF(0, 0, SIZE, SIZE), RADIUS, RADIUS)
    p.setClipPath(clip)

    # 底色
    g = QLinearGradient(0, 0, SIZE, SIZE)
    g.setColorAt(0.0, QColor("#F4F8FF"))
    g.setColorAt(0.55, QColor("#E3EEFD"))
    g.setColorAt(1.0, QColor("#CFE1FA"))
    p.fillRect(QRectF(0, 0, SIZE, SIZE), g)

    # 背景光斑
    p.setPen(Qt.NoPen)
    for cx, cy, r, a in [(70, 60, 150, 60), (400, 90, 120, 40), (250, 470, 220, 30)]:
        soft = QLinearGradient(cx, cy - r, cx, cy + r)
        soft.setColorAt(0.0, QColor(255, 255, 255, a))
        soft.setColorAt(1.0, QColor(255, 255, 255, 0))
        p.setBrush(soft)
        p.drawEllipse(QPointF(cx, cy), r, r)

    # 三排"同学"剪影：头 + 肩
    random.seed(20261121)
    rows = [(150, 34), (285, 30), (415, 32)]
    palette = ["#6E9BE8", "#5C88D6", "#7FA9EC", "#4F7BCC", "#8CB6F0"]
    for base_y, head_r in rows:
        count = 3
        step = SIZE / (count + 1)
        for i in range(count):
            cx = step * (i + 1) + random.uniform(-6, 6)
            col = QColor(random.choice(palette))
            col.setAlpha(255)

            # 肩
            bw, bh = head_r * 2.5, head_r * 1.9
            body = QPainterPath()
            body.addRoundedRect(
                QRectF(cx - bw / 2, base_y + head_r * 0.9, bw, bh),
                bw * 0.35, bw * 0.35,
            )
            p.setBrush(col)
            p.drawPath(body)

            # 头
            head = QColor(col)
            head = head.lighter(112)
            p.setBrush(head)
            p.drawEllipse(QPointF(cx, base_y), head_r * 0.8, head_r * 0.8)

    # 底部压一层白，像照片下缘
    fade = QLinearGradient(0, SIZE * 0.72, 0, SIZE)
    fade.setColorAt(0.0, QColor(255, 255, 255, 0))
    fade.setColorAt(1.0, QColor(255, 255, 255, 110))
    p.fillRect(QRectF(0, SIZE * 0.72, SIZE, SIZE * 0.28), fade)

    # 内描边
    p.setClipping(False)
    p.setBrush(Qt.NoBrush)
    p.setPen(QColor(255, 255, 255, 120))
    p.drawRoundedRect(QRectF(1, 1, SIZE - 2, SIZE - 2), RADIUS, RADIUS)
    p.end()

    out = os.path.join(
        os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "class.png"
    )
    os.makedirs(os.path.dirname(out), exist_ok=True)
    if not img.save(out):
        print("保存失败", file=sys.stderr)
        return 1
    print(f"已生成 {out}  {img.width()}x{img.height()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
