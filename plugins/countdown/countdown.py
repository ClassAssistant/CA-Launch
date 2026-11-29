"""
高考倒计时（课堂助手插件）

从电子课表项目的 schedule_countdown.py 抽出来的独立插件：
只依赖 PySide6 与标准库，不引用任何宿主项目的模块。

行为与原模块一致：
  · 无边框、白底、半透明小窗，显示「距离 XXXX 年高考还有 N 天」
  · 支持鼠标拖拽移动、Esc 关闭
  · 按屏幕分辨率等比缩放字号（2K / 4K 不会显得字小）
  · 每年 8 月 1 日自动把高考年份 +1，且当天只推一次

与宿主的关系：
  · 配置读写自己的 config.json（与本文件同目录），宿主的设置页通过
    设置页桥接写同一个文件；
  · 宿主用 `python countdown.py` 拉起本文件；
  · `python countdown.py --status` 只打印一行 JSON（年份 / 剩余天数），
    方便宿主或脚本读取状态。

独立运行：python countdown.py
"""
from __future__ import annotations

import json
import os
import sys
from datetime import datetime
from pathlib import Path

from PySide6.QtCore import Qt, QTimer
from PySide6.QtGui import QFont
from PySide6.QtWidgets import QApplication, QLabel, QVBoxLayout, QWidget

# ================================================================
#  路径与配置
# ================================================================
SELF_DIR: Path = Path(__file__).resolve().parent
CONFIG_PATH: Path = SELF_DIR / "config.json"

GK_YEAR_START: int = 2026
GK_YEAR_COUNT: int = 50
GK_YEAR_END: int = GK_YEAR_START + GK_YEAR_COUNT - 1  # 2075

DEFAULT_OPACITY: float = 0.7


def gk_year_options() -> list[int]:
    """可选的高考年份（2026 ~ 2075）。"""
    return list(range(GK_YEAR_START, GK_YEAR_END + 1))


def default_gk_year() -> int:
    """默认年份：最近一个 6 月 7 日还没到的高考年份。"""
    today = datetime.now()
    year = today.year
    if today > datetime(year, 6, 7):
        year += 1
    return max(GK_YEAR_START, min(year, GK_YEAR_END))


def resolve_gk_year(stored_year: int, last_modified: str = "", today: datetime | None = None):
    """每年 8 月 1 日把年份 +1，当天只推一次。返回 (year, last_modified)。"""
    if today is None:
        today = datetime.now()
    try:
        year = int(stored_year)
    except (TypeError, ValueError):
        year = GK_YEAR_START
    year = max(GK_YEAR_START, min(year, GK_YEAR_END))

    if today.month == 8 and today.day == 1:
        today_str = today.strftime("%Y-%m-%d")
        if last_modified != today_str:
            return min(year + 1, GK_YEAR_END), today_str

    return year, last_modified


def compute_countdown_days(gk_year: int, today: datetime | None = None) -> int:
    """距离 gk_year 年 6 月 7 日的天数；已过则为 0。

    按**日期**相减（不含时刻），这样一天之内数值稳定，也和设置页的显示一致。
    """
    if today is None:
        today = datetime.now()
    target = datetime(int(gk_year), 6, 7).date()
    return max((target - today.date()).days, 0)


def load_config() -> dict:
    """读取 config.json；缺失或损坏时返回默认配置（不抛异常）。"""
    cfg: dict = {
        "gk_year": default_gk_year(),
        "opacity": DEFAULT_OPACITY,
        "last_modified": "",
    }
    try:
        data = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
        if isinstance(data, dict):
            if "gk_year" in data:
                cfg["gk_year"] = data["gk_year"]
            if "opacity" in data:
                cfg["opacity"] = data["opacity"]
            if "last_modified" in data:
                cfg["last_modified"] = str(data["last_modified"])
    except (OSError, json.JSONDecodeError, ValueError):
        pass
    return cfg


def save_config(cfg: dict) -> bool:
    """写回 config.json（原子写，失败返回 False）。"""
    try:
        tmp = CONFIG_PATH.with_suffix(".json.tmp")
        tmp.write_text(json.dumps(cfg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        tmp.replace(CONFIG_PATH)
        return True
    except OSError:
        return False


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
class GaokaoCountdownWindow(QWidget):
    """无边框半透明小窗：上行标题、下行天数（红色）。"""

    def __init__(
        self,
        gk_year: int = GK_YEAR_START,
        screen_width: int = 1920,
        screen_height: int = 1080,
        opacity: float = DEFAULT_OPACITY,
        parent_pid: int = 0,
        parent: QWidget | None = None,
    ) -> None:
        super().__init__(parent)

        self._gk_year: int = int(gk_year)
        self._screen_width: int = int(screen_width)
        self._screen_height: int = int(screen_height)
        self._opacity: float = float(opacity)
        self._parent_pid: int = int(parent_pid)
        self._drag_offset = None

        self._setup_window()
        self._build_ui()
        self._update_content()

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
        """把配置应用到正在显示的窗口上（年份、不透明度、天数）。"""
        year, _ = resolve_gk_year(cfg.get("gk_year", default_gk_year()),
                                  cfg.get("last_modified", ""))
        try:
            opacity = float(cfg.get("opacity", DEFAULT_OPACITY))
        except (TypeError, ValueError):
            opacity = DEFAULT_OPACITY
        self._gk_year = year
        self._opacity = max(0.1, min(opacity, 1.0))
        self.setWindowOpacity(self._opacity)
        self._update_content()

    # ------------------------------------------------------------
    def _setup_window(self) -> None:
        self.setWindowTitle("高考倒计时")
        self.setWindowFlags(Qt.FramelessWindowHint | Qt.Tool)
        self.setWindowOpacity(self._opacity)
        self.setAttribute(Qt.WA_TranslucentBackground, False)
        self.setAutoFillBackground(True)
        self.setStyleSheet("background-color: white;")

        win_w = int(self._screen_width * (635 / 1920))
        win_h = int(self._screen_height * (400 / 1920))
        pos_x = int(self._screen_width * (1105 / 1920))
        pos_y = int(self._screen_height * (200 / 1920))
        self.setGeometry(pos_x, pos_y, win_w, win_h)

    def _build_ui(self) -> None:
        scale = min(self._screen_width / 1920.0, self._screen_height / 1080.0)
        scale = max(1.0, min(scale, 2.0))

        layout = QVBoxLayout(self)
        layout.setContentsMargins(0, 0, 0, 0)
        layout.setSpacing(int(8 * scale))
        layout.addStretch(1)

        self._label_title = QLabel("", self)
        self._label_title.setFont(QFont("微软雅黑", int(25 * scale)))
        self._label_title.setStyleSheet("color: black; background: transparent;")
        self._label_title.setAlignment(Qt.AlignCenter)
        layout.addWidget(self._label_title, 0, Qt.AlignCenter)

        self._label_days = QLabel("", self)
        self._label_days.setFont(QFont("微软雅黑", int(40 * scale)))
        self._label_days.setStyleSheet("color: red; background: transparent;")
        self._label_days.setAlignment(Qt.AlignCenter)
        layout.addWidget(self._label_days, 0, Qt.AlignCenter)

        layout.addStretch(1)

    def _update_content(self) -> None:
        days = compute_countdown_days(self._gk_year)
        self._label_title.setText(f"距离{self._gk_year}年高考还有")
        self._label_days.setText(f"{days}天")

    def set_gk_year(self, gk_year: int) -> None:
        try:
            self._gk_year = int(gk_year)
        except (TypeError, ValueError):
            self._gk_year = GK_YEAR_START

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
    year, last_modified = resolve_gk_year(cfg.get("gk_year", default_gk_year()),
                                          cfg.get("last_modified", ""))
    if year != cfg.get("gk_year") or last_modified != cfg.get("last_modified"):
        cfg["gk_year"] = year
        cfg["last_modified"] = last_modified
        save_config(cfg)

    app = QApplication(qt_argv(sys.argv))
    screen = app.primaryScreen()
    sw = screen.size().width() if screen is not None else 1920
    sh = screen.size().height() if screen is not None else 1080

    opacity = float(cfg.get("opacity", DEFAULT_OPACITY))
    win = GaokaoCountdownWindow(
        gk_year=year,
        screen_width=sw,
        screen_height=sh,
        opacity=opacity,
        parent_pid=parent_pid,
    )
    win.show()
    win.raise_()
    win.activateWindow()
    return app.exec()


def print_status() -> int:
    """--status：打印一行 JSON，供宿主读取当前状态。"""
    cfg = load_config()
    year, _ = resolve_gk_year(cfg.get("gk_year", default_gk_year()),
                              cfg.get("last_modified", ""))
    payload = {
        "gk_year": year,
        "days": compute_countdown_days(year),
        "exam_date": f"{year}-06-07",
        "opacity": cfg.get("opacity", DEFAULT_OPACITY),
    }
    print(json.dumps(payload, ensure_ascii=False))
    return 0


def main() -> int:
    if "--status" in sys.argv:
        return print_status()
    return run_window(parent_pid=parse_parent_pid(sys.argv))


if __name__ == "__main__":
    sys.exit(main())
