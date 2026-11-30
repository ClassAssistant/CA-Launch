"""
通用倒计时（课堂助手插件）

可以是高考 / 中考 / 期末考，也可以是春节、国庆、生日等任意日期。
显示的两行文字都由配置里的模板决定，占位符写法与 Python 的 str.format 一致：

    {name}    事件名称        如「高考」「春节」
    {year}    目标年份        如 2027（考试年 / 节日所在年）
    {month}   目标月份
    {day}     目标日
    {days}    剩余天数
    {date}    目标日期       2027-06-07

两种模式：

    mode = "exam"   考试类：用「年份 + 月/日」，每年 8 月 1 日把年份 +1（当天只推一次）
    mode = "date"   日期类：用「年份 + 月/日」，可开启「每年重复」，
                    日期过了就自动顺延到下一年（春节、国庆这类用这个）

行为：无边框半透明小窗、可拖拽、Esc 关闭、按屏幕分辨率缩放字号；
配置改了会热更新，不用重启；启动器退出（或被强杀）时自动关闭。

独立运行：python countdown.py
查看状态：python countdown.py --status
"""
from __future__ import annotations

import calendar
import json
import os
import sys
from datetime import date, datetime
from pathlib import Path

from PySide6.QtCore import Qt, QTimer
from PySide6.QtGui import QFont
from PySide6.QtWidgets import QApplication, QLabel, QVBoxLayout, QWidget

# ================================================================
#  路径与常量
# ================================================================
SELF_DIR: Path = Path(__file__).resolve().parent
CONFIG_PATH: Path = SELF_DIR / "config.json"

YEAR_MIN: int = 2000
YEAR_MAX: int = 2100
DEFAULT_OPACITY: float = 0.7

DEFAULT_TITLE_EXAM: str = "距离{year}年{name}还有"
DEFAULT_TITLE_DATE: str = "距离{name}还有"
DEFAULT_UNIT: str = "{days}天"

PLACEHOLDERS: tuple[str, ...] = ("name", "year", "month", "day", "days", "date")


# ================================================================
#  配置
# ================================================================
def default_config(today: datetime | None = None) -> dict:
    """默认：明年（若今年 6 月 7 日已过）的高考。"""
    if today is None:
        today = datetime.now()
    year = today.year
    if today > datetime(year, 6, 7):
        year += 1
    return {
        "name": "高考",
        "mode": "exam",
        "year": max(YEAR_MIN, min(year, YEAR_MAX)),
        "month": 6,
        "day": 7,
        "repeat": True,
        "title": DEFAULT_TITLE_EXAM,
        "unit": DEFAULT_UNIT,
        "opacity": DEFAULT_OPACITY,
        "last_modified": "",
    }


def _clamp_int(value, low: int, high: int, fallback: int) -> int:
    try:
        number = int(value)
    except (TypeError, ValueError):
        return fallback
    return max(low, min(number, high))


def _clamp_date(year, month, day) -> date:
    """年月日夹到合法范围（2 月 30 日这类会落到当月最后一天）。"""
    y = _clamp_int(year, YEAR_MIN, YEAR_MAX, datetime.now().year)
    m = _clamp_int(month, 1, 12, 1)
    last_day = calendar.monthrange(y, m)[1]
    d = _clamp_int(day, 1, last_day, 1)
    return date(y, m, d)


def normalize(raw: dict) -> dict:
    """把任意配置（含旧版 gk_year）规范成当前结构。"""
    cfg = default_config()

    if isinstance(raw, dict):
        # 旧版：{"gk_year": 2027, "opacity": 0.7, "last_modified": ...}
        if "gk_year" in raw and "mode" not in raw:
            cfg["name"] = "高考"
            cfg["mode"] = "exam"
            cfg["year"] = _clamp_int(raw.get("gk_year"), YEAR_MIN, YEAR_MAX, cfg["year"])
            cfg["month"] = 6
            cfg["day"] = 7
            cfg["title"] = DEFAULT_TITLE_EXAM
            cfg["unit"] = DEFAULT_UNIT
            cfg["last_modified"] = str(raw.get("last_modified") or "")
        else:
            for key in cfg:
                if key in raw:
                    cfg[key] = raw[key]

    cfg["name"] = str(cfg.get("name") or "倒计时").strip()[:20] or "倒计时"
    cfg["mode"] = "date" if str(cfg.get("mode")) == "date" else "exam"
    cfg["year"] = _clamp_int(cfg.get("year"), YEAR_MIN, YEAR_MAX, default_config()["year"])
    cfg["month"] = _clamp_int(cfg.get("month"), 1, 12, 6)
    cfg["day"] = _clamp_int(cfg.get("day"), 1, 31, 7)
    cfg["repeat"] = bool(cfg.get("repeat", True))
    cfg["title"] = str(cfg.get("title") or "").strip() or (
        DEFAULT_TITLE_EXAM if cfg["mode"] == "exam" else DEFAULT_TITLE_DATE)
    cfg["unit"] = str(cfg.get("unit") or "").strip() or DEFAULT_UNIT
    try:
        cfg["opacity"] = max(0.1, min(float(cfg.get("opacity", DEFAULT_OPACITY)), 1.0))
    except (TypeError, ValueError):
        cfg["opacity"] = DEFAULT_OPACITY
    cfg["last_modified"] = str(cfg.get("last_modified") or "")
    return cfg


def load_config() -> dict:
    try:
        return normalize(json.loads(CONFIG_PATH.read_text(encoding="utf-8-sig")))
    except (OSError, json.JSONDecodeError, ValueError):
        return default_config()


def save_config(cfg: dict) -> bool:
    try:
        tmp = CONFIG_PATH.with_suffix(".json.tmp")
        tmp.write_text(json.dumps(cfg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        tmp.replace(CONFIG_PATH)
        return True
    except OSError:
        return False


# ================================================================
#  考试年份滚动（每年 8 月 1 日 +1，当天只推一次）
# ================================================================
def apply_year_roll(cfg: dict, today: datetime | None = None) -> bool:
    """exam 模式下每年 8 月 1 日把年份 +1；返回是否改动。"""
    if cfg.get("mode") != "exam":
        return False
    if today is None:
        today = datetime.now()
    if today.month != 8 or today.day != 1:
        return False

    stamp = today.strftime("%Y-%m-%d")
    if cfg.get("last_modified") == stamp:
        return False

    year = _clamp_int(cfg.get("year"), YEAR_MIN, YEAR_MAX, YEAR_MIN)
    cfg["year"] = min(year + 1, YEAR_MAX)
    cfg["last_modified"] = stamp
    return True


# ================================================================
#  目标日期与天数
# ================================================================
def resolve_target(cfg: dict, today: date | None = None) -> date:
    """算出这一轮倒计时的目标日期。

    date 模式且开启「每年重复」时，日期已过就顺延到下一年。
    """
    if today is None:
        today = date.today()

    year = _clamp_int(cfg.get("year"), YEAR_MIN, YEAR_MAX, today.year)
    target = _clamp_date(year, cfg.get("month"), cfg.get("day"))

    if cfg.get("mode") == "date" and cfg.get("repeat", True):
        guard = 0
        while target < today and year < YEAR_MAX and guard < 100:
            year += 1
            target = _clamp_date(year, cfg.get("month"), cfg.get("day"))
            guard += 1
    return target


def compute_days(cfg: dict, today: date | None = None) -> int:
    if today is None:
        today = date.today()
    return max((resolve_target(cfg, today) - today).days, 0)


# ================================================================
#  文字模板（Python str.format 风格，未知占位符原样保留）
# ================================================================
class _SafeValues(dict):
    def __missing__(self, key):  # 未知占位符不抛异常
        return "{" + str(key) + "}"


def render_template(template: str, values: dict) -> str:
    try:
        return str(template).format_map(_SafeValues(values))
    except (ValueError, IndexError, AttributeError):   # 半个大括号之类
        return str(template)


def render_text(cfg: dict, today: date | None = None) -> tuple[str, str, int, date]:
    """返回 (第一行, 第二行, 剩余天数, 目标日期)。"""
    if today is None:
        today = date.today()
    target = resolve_target(cfg, today)
    days = max((target - today).days, 0)
    values = {
        "name": cfg.get("name", ""),
        "year": target.year,
        "month": target.month,
        "day": target.day,
        "days": days,
        "date": target.strftime("%Y-%m-%d"),
    }
    return (
        render_template(cfg.get("title", DEFAULT_TITLE_EXAM), values),
        render_template(cfg.get("unit", DEFAULT_UNIT), values),
        days,
        target,
    )


# ================================================================
#  父进程存活检测
# ================================================================
def pid_alive(pid: int) -> bool:
    """宿主进程是否还活着（启动器被强杀时插件要自己退出）。"""
    if pid <= 0:
        return True
    if os.name == "nt":
        import ctypes

        SYNCHRONIZE = 0x00100000
        WAIT_TIMEOUT = 0x00000102
        kernel32 = ctypes.windll.kernel32
        handle = kernel32.OpenProcess(SYNCHRONIZE, False, pid)
        if not handle:
            return False
        try:
            return kernel32.WaitForSingleObject(handle, 0) == WAIT_TIMEOUT
        finally:
            kernel32.CloseHandle(handle)
    try:
        os.kill(pid, 0)
        return True
    except OSError:
        return False


# ================================================================
#  倒计时窗口
# ================================================================
class CountdownWindow(QWidget):
    """无边框半透明小窗：第一行标题、第二行天数（红色）。"""

    def __init__(
        self,
        cfg: dict | None = None,
        screen_width: int = 1920,
        screen_height: int = 1080,
        parent_pid: int = 0,
        parent: QWidget | None = None,
    ) -> None:
        super().__init__(parent)

        self._cfg: dict = cfg if cfg is not None else default_config()
        self._screen_width: int = int(screen_width)
        self._screen_height: int = int(screen_height)
        self._parent_pid: int = int(parent_pid)
        self._drag_offset = None

        self._setup_window()
        self._build_ui()
        self.refresh_text()

        # 配置热更新：设置页保存后不用重启插件
        self._config_stamp = self._config_stamp_now()
        self._watch_timer = QTimer(self)
        self._watch_timer.setInterval(800)
        self._watch_timer.timeout.connect(self._poll_config)
        self._watch_timer.start()

        # 宿主退出（含被强杀）时自动关闭
        if self._parent_pid > 0:
            self._guard_timer = QTimer(self)
            self._guard_timer.setInterval(2000)
            self._guard_timer.timeout.connect(self._check_parent)
            self._guard_timer.start()

    # ------------------------------------------------------------
    def _config_stamp_now(self):
        try:
            st = CONFIG_PATH.stat()
            return (st.st_mtime_ns, st.st_size)
        except OSError:
            return None

    def _poll_config(self) -> None:
        stamp = self._config_stamp_now()
        if stamp is None or stamp == self._config_stamp:
            return
        self._config_stamp = stamp
        self.apply_config(load_config())

    def _check_parent(self) -> None:
        if not pid_alive(self._parent_pid):
            self.close()

    def apply_config(self, cfg: dict) -> None:
        """把配置应用到正在显示的窗口上（文字、日期、不透明度）。"""
        self._cfg = cfg if cfg is not None else default_config()
        self.setWindowOpacity(self._cfg.get("opacity", DEFAULT_OPACITY))
        self.refresh_text()

    # ------------------------------------------------------------
    def _setup_window(self) -> None:
        self.setWindowTitle("倒计时")
        self.setWindowFlags(Qt.FramelessWindowHint | Qt.Tool)
        self.setWindowOpacity(self._cfg.get("opacity", DEFAULT_OPACITY))
        self.setAttribute(Qt.WA_TranslucentBackground, False)
        self.setAutoFillBackground(True)
        self.setStyleSheet("background-color: white;")

        win_w = int(self._screen_width * (635 / 1920))
        win_h = int(self._screen_height * (400 / 1920))
        pos_x = int(self._screen_width * (1105 / 1920))
        pos_y = int(self._screen_height * (200 / 1920))
        self.setGeometry(pos_x, pos_y, win_w, win_h)

    def _build_ui(self) -> None:
        self._scale = max(1.0, min(min(self._screen_width / 1920.0,
                                       self._screen_height / 1080.0), 2.0))

        layout = QVBoxLayout(self)
        layout.setContentsMargins(0, 0, 0, 0)
        layout.setSpacing(int(8 * self._scale))
        layout.addStretch(1)

        self._label_title = QLabel("", self)
        self._label_title.setStyleSheet("color: black; background: transparent;")
        self._label_title.setAlignment(Qt.AlignCenter)
        layout.addWidget(self._label_title, 0, Qt.AlignCenter)

        self._label_days = QLabel("", self)
        self._label_days.setStyleSheet("color: red; background: transparent;")
        self._label_days.setAlignment(Qt.AlignCenter)
        layout.addWidget(self._label_days, 0, Qt.AlignCenter)

        layout.addStretch(1)

    def _fit_font(self, label: QLabel, base_pt: float, text: str) -> None:
        """文字太长时自动缩字号，保证不出窗。"""
        limit = int(self.width() * 0.92) if self.width() > 0 else int(self._screen_width * 0.33)
        size = max(8, int(base_pt))
        label.setFont(QFont("微软雅黑", size))
        while size > 8 and label.fontMetrics().horizontalAdvance(text) > limit:
            size -= 1
            label.setFont(QFont("微软雅黑", size))

    def refresh_text(self) -> None:
        title, unit_text, _days, _target = render_text(self._cfg)
        self._label_title.setText(title)
        self._label_days.setText(unit_text)
        self._fit_font(self._label_title, 25 * self._scale, title)
        self._fit_font(self._label_days, 40 * self._scale, unit_text)

    # ------------------------------------------------------------
    def mousePressEvent(self, event):  # noqa: N802
        if event.button() == Qt.LeftButton:
            self._drag_offset = event.globalPosition().toPoint() - self.frameGeometry().topLeft()
        super().mousePressEvent(event)

    def mouseMoveEvent(self, event):  # noqa: N802
        if self._drag_offset is not None and (event.buttons() & Qt.LeftButton):
            self.move(event.globalPosition().toPoint() - self._drag_offset)
        super().mouseMoveEvent(event)

    def mouseReleaseEvent(self, event):  # noqa: N802
        self._drag_offset = None
        super().mouseReleaseEvent(event)

    def keyPressEvent(self, event):  # noqa: N802
        if event.key() == Qt.Key_Escape:
            self.close()
            return
        super().keyPressEvent(event)

    def closeEvent(self, event):  # noqa: N802
        """窗口一关就退出进程。

        Qt.Tool 窗口关闭不会触发「最后一个窗口关闭 → 退出」，
        Esc、看门狗、宿主调用都要靠这里兜底。
        """
        super().closeEvent(event)
        app = QApplication.instance()
        if app is not None:
            app.quit()


# ================================================================
#  入口
# ================================================================
def parse_parent_pid(argv: list[str]) -> int:
    """从命令行取 --parent-pid（宿主进程号），没有则返回 0。"""
    for i, arg in enumerate(argv):
        if arg == "--parent-pid" and i + 1 < len(argv):
            try:
                return int(argv[i + 1])
            except ValueError:
                return 0
        if arg.startswith("--parent-pid="):
            try:
                return int(arg.split("=", 1)[1])
            except ValueError:
                return 0
    return 0


def qt_argv(argv: list[str]) -> list[str]:
    """去掉插件自己的参数，避免 Qt 收到不认识的选项。"""
    out = [argv[0]] if argv else []
    skip_next = False
    for arg in argv[1:]:
        if skip_next:
            skip_next = False
            continue
        if arg == "--parent-pid":
            skip_next = True
            continue
        if arg.startswith("--parent-pid="):
            continue
        out.append(arg)
    return out


def run_window(parent_pid: int = 0) -> int:
    cfg = load_config()

    # 每年 8 月 1 日自动进位：算出来变了就写回
    if apply_year_roll(cfg):
        save_config(cfg)

    app = QApplication(qt_argv(sys.argv))
    screen = app.primaryScreen()
    sw = screen.size().width() if screen is not None else 1920
    sh = screen.size().height() if screen is not None else 1080

    win = CountdownWindow(cfg=cfg, screen_width=sw, screen_height=sh, parent_pid=parent_pid)
    win.show()
    win.raise_()
    win.activateWindow()
    return app.exec()


def print_status() -> int:
    """--status：打印一行 JSON，供宿主或脚本读取。"""
    cfg = load_config()
    title, unit_text, days, target = render_text(cfg)
    payload = {
        "name": cfg["name"],
        "mode": cfg["mode"],
        "days": days,
        "target": target.strftime("%Y-%m-%d"),
        "title": title,
        "unit": unit_text,
        "text": f"{title}{unit_text}",
        "opacity": cfg["opacity"],
    }
    print(json.dumps(payload, ensure_ascii=False))
    return 0


def main() -> int:
    if "--status" in sys.argv:
        return print_status()
    return run_window(parent_pid=parse_parent_pid(sys.argv))


if __name__ == "__main__":
    sys.exit(main())
