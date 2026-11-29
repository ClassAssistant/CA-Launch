"""生成占位背景图（PCL 首页右侧那块的替身）。

用程序画而不是找图：不占版权、可复现、想换配色改两行即可。

用法：.venv\\Scripts\\python.exe tools\\make_background.py
"""
from __future__ import annotations

import math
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
    QPolygonF,
)

W, H = 1600, 1100

# 主色一系（比 PCL 的蓝略偏青，避免与其视觉识别混淆）
TOP = QColor("#3D8BF2")
BOTTOM = QColor("#0B2C6B")


def draw_cube(p: QPainter, x: float, y: float, s: float, top: QColor, left: QColor, right: QColor) -> None:
    """等距小方块：顶面 + 左面 + 右面。"""
    h = s * 0.5         # 半个高度
    # 顶面
    top_poly = QPolygonF([
        QPointF(x, y),
        QPointF(x + s, y - h),
        QPointF(x + 2 * s, y),
        QPointF(x + s, y + h),
    ])
    p.setBrush(top)
    p.setPen(Qt.NoPen)
    p.drawPolygon(top_poly)
    # 左面
    left_poly = QPolygonF([
        QPointF(x, y),
        QPointF(x + s, y + h),
        QPointF(x + s, y + h + s),
        QPointF(x, y + s),
    ])
    p.setBrush(left)
    p.drawPolygon(left_poly)
    # 右面
    right_poly = QPolygonF([
        QPointF(x + s, y + h),
        QPointF(x + 2 * s, y),
        QPointF(x + 2 * s, y + s),
        QPointF(x + s, y + h + s),
    ])
    p.setBrush(right)
    p.drawPolygon(right_poly)


def main() -> int:
    app = QGuiApplication(sys.argv[:1])  # noqa: F841  QPainter 需要 GUI 环境

    img = QImage(W, H, QImage.Format_ARGB32)
    img.fill(Qt.transparent)

    p = QPainter(img)
    p.setRenderHint(QPainter.Antialiasing, True)

    # 底色：上亮下暗的斜向渐变
    g = QLinearGradient(0, 0, W * 0.35, H)
    g.setColorAt(0.0, TOP)
    g.setColorAt(0.55, QColor("#1F5BB5"))
    g.setColorAt(1.0, BOTTOM)
    p.fillRect(QRectF(0, 0, W, H), g)

    # 一层软光斑，让画面不至于死板
    p.setPen(Qt.NoPen)
    for cx, cy, r, a in [
        (W * 0.18, H * 0.12, 520, 26),
        (W * 0.82, H * 0.18, 430, 18),
        (W * 0.62, H * 0.78, 600, 22),
    ]:
        rg = QLinearGradient(cx, cy - r, cx, cy + r)
        rg.setColorAt(0.0, QColor(255, 255, 255, a))
        rg.setColorAt(1.0, QColor(255, 255, 255, 0))
        p.setBrush(rg)
        p.drawEllipse(QPointF(cx, cy), r, r)

    # 等距方块群（右下角密集、左上角稀疏，形成一点透视感）
    random.seed(20261120)
    s = 54.0
    step_x = s * 2
    step_y = s
    rows = int(H / step_y) + 4
    cols = int(W / step_x) + 4
    for row in range(rows):
        for col in range(cols):
            x = col * step_x - (row % 2) * 0
            y = row * step_y + 120
            cx = x / W
            cy = y / H
            # 右上角留白，避免整屏全是方块
            if cx > 0.72 and cy < 0.30:
                continue
            depth = min(1.0, 0.35 + cx * 0.5 + cy * 0.4)
            if random.random() > depth + 0.15:
                continue
            lift = random.uniform(-0.35, 0.35) * s
            alpha = int(26 + 44 * depth)
            draw_cube(
                p, x, y + lift, s,
                QColor(120, 175, 255, alpha + 18),
                QColor(18, 52, 110, alpha + 24),
                QColor(32, 82, 165, alpha + 20),
            )

    # 顶部压暗一点，让上方的标题栏不糊
    overlay = QLinearGradient(0, 0, 0, H * 0.32)
    overlay.setColorAt(0.0, QColor(6, 20, 48, 90))
    overlay.setColorAt(1.0, QColor(6, 20, 48, 0))
    p.fillRect(QRectF(0, 0, W, H * 0.32), overlay)

    # 内描边，避免边缘和白色面板贴死
    p.setBrush(Qt.NoBrush)
    p.setPen(QColor(255, 255, 255, 22))
    p.drawRect(QRectF(0.5, 0.5, W - 1, H - 1))
    p.end()

    out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                       "assets", "background.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    if not img.save(out):
        print("保存失败", file=sys.stderr)
        return 1
    print(f"已生成 {out}  {img.width()}x{img.height()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
