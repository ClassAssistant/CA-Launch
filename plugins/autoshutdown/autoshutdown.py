"""
自动关机（课堂助手插件）

到设定时间弹出一个提醒窗口，倒计时结束后自动关机；倒计时期间可以取消。

配置（config.json）：

    {
      "enabled": true,          # 是否启用
      "time": "22:00",          # 关机时间 HH:MM
      "daily": true,            # 每天重复；false = 只在设定当天生效一次
      "countdown": 20,          # 提醒窗口的倒计时秒数
      "dryRun": false,          # 测试模式：只走到"要关机"这一步，不真的关机
      "lastFired": "",          # 最近一次触发的日期，防止同一天重复触发
      "previewOnce": false      # 设置页「试一试」用：置 true 后立即弹一次窗口
    }

行为：
  · 进程常驻，每秒检查一次是否到点；
  · 到点后弹出无边框窗口，20 秒倒计时（可配置）；
  · 「取消关机」= 关闭窗口，不再关机，继续等下一天；
  · 倒计时归零 → 调用系统关机（dryRun 时只打印日志）。

注意：插件随启动器一起退出，所以**关机提醒只在启动器开着时有效**。

独立运行：python autoshutdown.py
查看状态：python autoshutdown.py --status
测试预览：python autoshutdown.py --preview --dry-run
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
from datetime import date, datetime, timedelta
from pathlib import Path

from PySide6.QtCore import QObject, Qt, QTimer, Signal
from PySide6.QtGui import QColor, QFont, QPainter, QPainterPath, QPen
from PySide6.QtWidgets import (
    QApplication, QHBoxLayout, QLabel, QPushButton, QVBoxLayout, QWidget,
)

from typing import Annotated

# ================================================================
#  MSP SDK 可选导入 —— 没装时插件照常工作，只是不接入 MSP 网络
# ================================================================
try:
    from msp import MSPNode, Preset  # type: ignore
    _HAS_MSP: bool = True
except ImportError:  # pragma: no cover - 没装 SDK 时走这里
    MSPNode = None  # type: ignore
    Preset = None  # type: ignore
    _HAS_MSP = False

SELF_DIR: Path = Path(__file__).resolve().parent
CONFIG_PATH: Path = SELF_DIR / "config.json"

DEFAULT_COUNTDOWN: int = 20
CREATE_NO_WINDOW = 0x08000000 if os.name == "nt" else 0

ACCENT = "#1370F3"
ACCENT_DARK = "#0B5BCB"
TEXT = "#2B3038"
TEXT_DIM = "#6B7280"
DANGER = "#E03131"


# ================================================================
#  配置
# ================================================================
def default_config() -> dict:
    return {
        "enabled": True,
        "time": "22:00",
        "daily": True,
        "countdown": DEFAULT_COUNTDOWN,
        "dryRun": False,
        "msp": True,
        "lastFired": "",
        "previewOnce": False,
    }


def _clamp_int(value, low: int, high: int, fallback: int) -> int:
    try:
        number = int(value)
    except (TypeError, ValueError):
        return fallback
    return max(low, min(number, high))


def normalize_time(value) -> str:
    """'7:5' / '07:05' / '7：05' 都规范成 '07:05'；非法返回默认值。"""
    text = str(value or "").replace("：", ":").strip()
    parts = text.split(":")
    if len(parts) != 2:
        return default_config()["time"]
    try:
        hour, minute = int(parts[0]), int(parts[1])
    except ValueError:
        return default_config()["time"]
    if not (0 <= hour <= 23 and 0 <= minute <= 59):
        return default_config()["time"]
    return f"{hour:02d}:{minute:02d}"


def normalize(raw: dict) -> dict:
    cfg = default_config()
    if isinstance(raw, dict):
        for key in cfg:
            if key in raw:
                cfg[key] = raw[key]
    cfg["enabled"] = bool(cfg.get("enabled", True))
    cfg["time"] = normalize_time(cfg.get("time"))
    cfg["daily"] = bool(cfg.get("daily", True))
    cfg["countdown"] = _clamp_int(cfg.get("countdown"), 5, 300, DEFAULT_COUNTDOWN)
    cfg["dryRun"] = bool(cfg.get("dryRun", False))
    cfg["msp"] = bool(cfg.get("msp", True))
    cfg["lastFired"] = str(cfg.get("lastFired") or "")
    cfg["previewOnce"] = bool(cfg.get("previewOnce", False))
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
#  调度
# ================================================================
def parse_time(text: str) -> tuple[int, int]:
    hour, minute = normalize_time(text).split(":")
    return int(hour), int(minute)


def next_shutdown_at(cfg: dict, now: datetime | None = None) -> datetime | None:
    """算出下一次关机时间；不启用或已过（非每天）返回 None。"""
    if not cfg.get("enabled"):
        return None
    if now is None:
        now = datetime.now()

    hour, minute = parse_time(cfg.get("time", "22:00"))
    target = now.replace(hour=hour, minute=minute, second=0, microsecond=0)

    if target > now:
        return target

    # 今天的时间已过
    if cfg.get("daily"):
        return target + timedelta(days=1)
    return None


def fired_today(cfg: dict, now: datetime | None = None) -> bool:
    if now is None:
        now = datetime.now()
    return str(cfg.get("lastFired") or "") == now.strftime("%Y-%m-%d")


# ================================================================
#  关机
# ================================================================
def run_shutdown() -> bool:
    """调用系统关机；返回是否真的执行了。"""
    if os.name == "nt":
        command = ["shutdown", "/s", "/t", "0"]
    else:
        command = ["shutdown", "-h", "now"]
    try:
        subprocess.Popen(command, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         creationflags=CREATE_NO_WINDOW)
        return True
    except OSError as exc:
        print(f"[autoshutdown] 关机命令失败：{exc}", file=sys.stderr)
        return False


# ================================================================
#  提醒窗口
# ================================================================
class ShutdownWindow(QWidget):
    """无边框圆角窗口：倒计时 + 取消 / 立即关机。"""

    cancelled = Signal()
    expired = Signal()

    def __init__(self, seconds: int = DEFAULT_COUNTDOWN, reason: str = "",
                 parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self._total = max(1, int(seconds))
        self._left = self._total
        self._reason = (reason or "").strip()[:60]
        self._drag_offset = None

        self.setWindowTitle("自动关机提醒")
        self.setWindowFlags(Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool)
        self.setAttribute(Qt.WA_TranslucentBackground, True)
        self.setFixedSize(440, 250)

        self._build_ui()
        self._center_on_screen()

        self._tick_timer = QTimer(self)
        self._tick_timer.setInterval(1000)
        self._tick_timer.timeout.connect(self._tick)
        self._tick_timer.start()

    # ------------------------------------------------------------
    def _build_ui(self) -> None:
        layout = QVBoxLayout(self)
        layout.setContentsMargins(28, 26, 28, 22)
        layout.setSpacing(6)

        title = QLabel("电脑即将关机", self)
        title.setFont(QFont("微软雅黑", 15, QFont.Weight.DemiBold))
        title.setStyleSheet(f"color: {TEXT}; background: transparent;")
        title.setAlignment(Qt.AlignCenter)
        layout.addWidget(title)

        sub_text = (f"{self._reason} · 倒计时结束后关机"
                    if self._reason else "倒计时结束后自动关机，你可以取消")
        sub = QLabel(sub_text, self)
        sub.setFont(QFont("微软雅黑", 9))
        sub.setStyleSheet(f"color: {TEXT_DIM}; background: transparent;")
        sub.setAlignment(Qt.AlignCenter)
        layout.addWidget(sub)

        layout.addSpacing(8)

        self._count = QLabel(str(self._left), self)
        self._count.setFont(QFont("微软雅黑", 44, QFont.Weight.Bold))
        self._count.setStyleSheet(f"color: {DANGER}; background: transparent;")
        self._count.setAlignment(Qt.AlignCenter)
        layout.addWidget(self._count)

        unit = QLabel("秒", self)
        unit.setFont(QFont("微软雅黑", 10))
        unit.setStyleSheet(f"color: {TEXT_DIM}; background: transparent;")
        unit.setAlignment(Qt.AlignCenter)
        layout.addWidget(unit)

        layout.addStretch(1)

        row = QHBoxLayout()
        row.setSpacing(10)
        row.addStretch(1)

        self._cancel_btn = QPushButton("取消关机", self)
        self._cancel_btn.setFixedHeight(36)
        self._cancel_btn.setMinimumWidth(120)
        self._cancel_btn.setCursor(Qt.PointingHandCursor)
        self._cancel_btn.setStyleSheet(
            f"QPushButton {{ border: 0; border-radius: 6px; background: {ACCENT}; color: #fff;"
            f" font-family: 'Microsoft YaHei'; font-size: 13px; font-weight: 600; }}"
            f"QPushButton:hover {{ background: #2A7EF5; }}"
            f"QPushButton:pressed {{ background: {ACCENT_DARK}; }}")
        self._cancel_btn.clicked.connect(self.cancel)

        self._now_btn = QPushButton("立即关机", self)
        self._now_btn.setFixedHeight(36)
        self._now_btn.setMinimumWidth(96)
        self._now_btn.setCursor(Qt.PointingHandCursor)
        self._now_btn.setStyleSheet(
            "QPushButton { border: 1px solid #E3E8EF; border-radius: 6px; background: #fff;"
            " color: #6B7280; font-family: 'Microsoft YaHei'; font-size: 13px; }"
            "QPushButton:hover { background: #F6F8FB; border-color: #C9D3E0; }")
        self._now_btn.clicked.connect(self.expire)

        # 「立即关机」在左，「取消关机」在右（主按钮靠右）
        row.addWidget(self._now_btn)
        row.addWidget(self._cancel_btn)

        row.addStretch(1)
        layout.addLayout(row)

    def _center_on_screen(self) -> None:
        screen = QApplication.primaryScreen()
        if screen is None:
            return
        geo = screen.availableGeometry()
        self.move(geo.center().x() - self.width() // 2,
                  geo.center().y() - self.height() // 2)

    # ------------------------------------------------------------
    def paintEvent(self, event):  # noqa: N802
        painter = QPainter(self)
        painter.setRenderHint(QPainter.Antialiasing, True)

        rect = self.rect().adjusted(1, 1, -1, -1)
        path = QPainterPath()
        path.addRoundedRect(rect, 12, 12)

        painter.fillPath(path, QColor("#FFFFFF"))
        painter.setPen(QPen(QColor("#E3E8EF"), 1))
        painter.drawPath(path)

        # 底部剩余时间进度条
        if self._total > 0:
            ratio = max(0.0, min(self._left / float(self._total), 1.0))
            bar_top = self.height() - 6
            width = int((self.width() - 2) * ratio)
            if width > 0:
                painter.fillRect(1, bar_top, width, 4, QColor(ACCENT))

    # ------------------------------------------------------------
    def _tick(self) -> None:
        self._left -= 1
        if self._left <= 0:
            self._tick_timer.stop()
            self._count.setText("0")
            self.update()
            self.expire()
            return
        self._count.setText(str(self._left))
        self.update()

    def cancel(self) -> None:
        self._tick_timer.stop()
        self.cancelled.emit()
        self.close()

    def expire(self) -> None:
        self._tick_timer.stop()
        self.expired.emit()
        self.close()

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
            self.cancel()
            return
        super().keyPressEvent(event)


# ================================================================
#  调度器
# ================================================================
class ShutdownScheduler(QObject):
    """常驻：盯着时间，到点弹窗口，倒计时结束关机。"""

    def __init__(self, cfg: dict | None = None, force_dry_run: bool = False) -> None:
        super().__init__()
        self._cfg = cfg if cfg is not None else load_config()
        self._force_dry_run = force_dry_run
        self._window: ShutdownWindow | None = None
        # 已锁定的一次目标时间；每次触发/改配置后重新算，避免"到点那一刻
        # 重新计算时把今天的目标算成已过期、直接跳到明天"。
        self._target: datetime | None = None

        self._config_stamp = self._stamp()
        self._arm()

        self._timer = QTimer(self)
        self._timer.setInterval(1000)
        self._timer.timeout.connect(self._tick)
        self._timer.start()

        if self._cfg.get("previewOnce"):
            QTimer.singleShot(600, self.preview)

    def _arm(self) -> None:
        """锁定下一次关机时间（只在启动、改配置、触发后用）。"""
        self._target = next_shutdown_at(self._cfg)
        if os.environ.get("AS_DEBUG"):
            print(f"[as] arm target={self._target}", file=sys.stderr)

    # ------------------------------------------------------------
    def _stamp(self):
        try:
            st = CONFIG_PATH.stat()
            return (st.st_mtime_ns, st.st_size)
        except OSError:
            return None

    def _reload_if_changed(self) -> bool:
        stamp = self._stamp()
        if stamp is None or stamp == self._config_stamp:
            return False
        self._config_stamp = stamp
        self._cfg = load_config()
        print("[autoshutdown] 配置已更新", file=sys.stderr)
        self._arm()
        if self._cfg.get("previewOnce"):
            self.preview()
        return True

    def _dry_run(self) -> bool:
        return self._force_dry_run or bool(self._cfg.get("dryRun"))

    # ------------------------------------------------------------
    def _tick(self) -> None:
        self._reload_if_changed()
        if self._window is not None:
            return  # 窗口已经开着，等用户操作

        cfg = self._cfg
        if not cfg.get("enabled"):
            return
        if fired_today(cfg):
            return

        # 目标时间只在启动/改配置/取消/新的一天时重算，避免到点那一刻被算成"已过"
        if self._target is None:
            self._arm()

        target = self._target
        if os.environ.get("AS_DEBUG"):
            print(f"[as] now={datetime.now():%H:%M:%S} time={cfg.get('time')} "
                  f"target={target} lastFired={cfg.get('lastFired')!r}", file=sys.stderr)
        if target is None:
            return
        if datetime.now() < target:
            return

        # 到点：先记下今天已触发，再弹窗
        self._target = None
        cfg["lastFired"] = datetime.now().strftime("%Y-%m-%d")
        save_config(cfg)
        self._config_stamp = self._stamp()
        self._show_window(cfg, preview=False)

    def preview(self) -> None:
        """设置页「试一试」：立即弹一次窗口，不真正关机。"""
        if self._window is not None:
            return
        cfg = load_config()
        if cfg.get("previewOnce"):
            cfg["previewOnce"] = False
            save_config(cfg)
            self._config_stamp = self._stamp()
        self._cfg = cfg
        self._show_window(cfg, preview=True)

    def _show_window(self, cfg: dict, preview: bool,
                     seconds: int | None = None, reason: str = "") -> None:
        if seconds is None:
            seconds = _clamp_int(cfg.get("countdown"), 5, 300, DEFAULT_COUNTDOWN)
        else:
            seconds = _clamp_int(seconds, 5, 300, DEFAULT_COUNTDOWN)
        window = ShutdownWindow(seconds, reason=reason)
        self._window = window

        def on_cancelled() -> None:
            print("[autoshutdown] 用户取消了关机", file=sys.stderr)
            self._window = None
            self._arm()          # 继续等下一次（明天）

        def on_expired() -> None:
            self._window = None
            if preview:
                print("[autoshutdown] 预览结束（不关机）", file=sys.stderr)
                self._arm()
                return
            if self._dry_run():
                print("[autoshutdown] 测试模式：本应关机，已跳过", file=sys.stderr)
                self._arm()
                return
            print("[autoshutdown] 执行关机", file=sys.stderr)
            run_shutdown()

        window.cancelled.connect(on_cancelled)
        window.expired.connect(on_expired)
        window.show()
        window.raise_()
        window.activateWindow()
        QApplication.beep()

    def show_warning(self, seconds: int = 0, reason: str = "", preview: bool = False) -> bool:
        """弹一次关机提醒（MSP 工具与设置页预览都走这里）。

        返回 False 表示窗口已经开着，本次请求被忽略。
        """
        if self._window is not None:
            print("[autoshutdown] 已有提醒窗口在显示，忽略新的请求", file=sys.stderr)
            return False
        self._show_window(self._cfg, preview=preview,
                          seconds=seconds or None, reason=reason)
        return True

    # ------------------------------------------------------------
    def status(self) -> dict:
        cfg = self._cfg
        target = next_shutdown_at(cfg)
        return {
            "enabled": bool(cfg.get("enabled")),
            "time": cfg.get("time"),
            "daily": bool(cfg.get("daily")),
            "countdown": cfg.get("countdown"),
            "dryRun": bool(cfg.get("dryRun")),
            "next": target.strftime("%Y-%m-%d %H:%M") if target else "",
            "windowOpen": self._window is not None,
        }


# ================================================================
#  MSP 节点 —— 对外只提供一个工具：shutdown
# ================================================================
def _nodes_dir() -> str:
    """MSP 节点注册目录：**项目内的** `.msp/nodes`（见 msp_paths.py）。

    规矩是启动器定的：所有节点的声明文件都放在启动器根目录的 .msp/nodes 下，
    不再写用户主目录的 ~/.msp。这里优先用启动器的 msp_paths，取不到再自己算。
    """
    base = Path(__file__).resolve().parents[2]
    if str(base) not in sys.path:
        sys.path.insert(0, str(base))
    try:
        from msp_paths import nodes_dir as _dir
        return _dir()
    except ImportError:
        path = base / ".msp" / "nodes"
        try:
            path.mkdir(parents=True, exist_ok=True)
        except OSError:
            pass
        return str(path)


class MspBridge(QObject):
    """把插件注册成 MSP 网络里的一个节点。

    · 角色：``Preset.LOCAL_TOOL`` —— 只提供工具，不主动发现别人（accept-only）；
    · 工具：``shutdown`` —— 弹出关机提醒窗口，倒计时结束后关机；
    · 线程：MSP 在后台线程调用工具，所以工具里只 emit 信号，
      真正的窗口创建在 Qt 主线程完成（Qt 会自动排队）。
    """

    NODE_ID: str = "autoshutdown"
    TOOL_NAME: str = "shutdown"

    #: (倒计时秒数, 关机原因) —— 由工具线程发出，主线程接收
    shutdown_requested = Signal(int, str)

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._node = None
        self._endpoint: str = ""
        self._error: str = ""
        self.default_seconds: int = DEFAULT_COUNTDOWN

    # ------------------------------------------------------------
    @property
    def running(self) -> bool:
        return self._node is not None

    @property
    def endpoint(self) -> str:
        return self._endpoint

    @property
    def error(self) -> str:
        return self._error

    def start(self, default_seconds: int = DEFAULT_COUNTDOWN) -> bool:
        """启动节点并注册工具；返回是否启动成功。"""
        if not _HAS_MSP:
            self._error = "未安装 msp-py（pip install msp-py）"
            return False
        if self._node is not None:
            return True

        self.default_seconds = _clamp_int(default_seconds, 5, 300, DEFAULT_COUNTDOWN)
        try:
            node = MSPNode(self.NODE_ID, preset=Preset.LOCAL_TOOL,  # type: ignore
                           nodes_dir=_nodes_dir())
            node.tool(self.TOOL_NAME, "弹出关机提醒窗口，倒计时结束后关机")(_tool_shutdown)
            node.on_connected(lambda peer_id, manifest: print(
                f"[autoshutdown] MSP 节点已连接：{peer_id}", file=sys.stderr))
            node.on_disconnected(lambda peer_id: print(
                f"[autoshutdown] MSP 节点已断开：{peer_id}", file=sys.stderr))
            node.start(settle=False)
        except Exception as exc:  # noqa: BLE001
            self._error = f"节点启动失败：{exc}"
            self._node = None
            print(f"[autoshutdown] {self._error}", file=sys.stderr)
            return False

        self._node = node
        self._endpoint = str(getattr(node, "endpoint", "") or "")
        self._error = ""
        _set_active_bridge(self)
        print(f"[autoshutdown] MSP 节点已启动：node_id={self.NODE_ID} "
              f"tool={self.TOOL_NAME} endpoint={self._endpoint}", file=sys.stderr)
        return True

    def stop(self) -> None:
        node = self._node
        self._node = None
        _set_active_bridge(None)
        if node is None:
            return
        try:
            node.stop()
            print("[autoshutdown] MSP 节点已停止", file=sys.stderr)
        except Exception as exc:  # noqa: BLE001
            print(f"[autoshutdown] MSP 节点停止失败（忽略）：{exc}", file=sys.stderr)

    # ------------------------------------------------------------
    def status(self) -> dict:
        return {
            "available": _HAS_MSP,
            "running": self.running,
            "node": self.NODE_ID,
            "tool": self.TOOL_NAME,
            "endpoint": self._endpoint,
            "error": self._error,
        }


#: 当前生效的桥（MSP 在别的线程调用工具时用它把请求转回主线程）
_ACTIVE_BRIDGE: "MspBridge | None" = None


def _set_active_bridge(bridge: "MspBridge | None") -> None:
    global _ACTIVE_BRIDGE
    _ACTIVE_BRIDGE = bridge


def _tool_shutdown(
    reason: Annotated[str, "关机原因，会显示在提醒窗口里"] = "",
    seconds: Annotated[int, "提醒窗口的倒计时秒数，0 表示使用插件设置"] = 0,
) -> dict:
    """弹出关机提醒窗口，倒计时结束后关机。

    注意：本函数由 MSP 在后台线程调用，**不要碰任何 Qt 控件**；
    只把请求通过信号发回主线程，然后立刻返回。
    """
    bridge = _ACTIVE_BRIDGE
    if bridge is None:
        return {"status": "err", "message": "关机节点未就绪"}

    try:
        secs = int(seconds)
    except (TypeError, ValueError):
        secs = 0
    secs = _clamp_int(secs, 5, 300, bridge.default_seconds) if secs > 0 else bridge.default_seconds

    bridge.shutdown_requested.emit(secs, str(reason or ""))
    print(f"[autoshutdown] MSP 调用 shutdown：{secs} 秒 · 原因={reason!r}", file=sys.stderr)
    return {
        "status": "ok",
        "countdown": secs,
        "message": f"已弹出关机提醒，{secs} 秒后关机（可取消）",
    }


# ================================================================
#  入口
# ================================================================
def parse_parent_pid(argv: list[str]) -> int:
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


def pid_alive(pid: int) -> bool:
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


def qt_argv(argv: list[str]) -> list[str]:
    """去掉插件自己的参数，别让 Qt 报错。"""
    out = [argv[0]] if argv else []
    flags = ("--parent-pid", "--preview", "--dry-run")
    skip_next = False
    for arg in argv[1:]:
        if skip_next:
            skip_next = False
            continue
        if arg in flags:
            if arg == "--parent-pid":
                skip_next = True
            continue
        if arg.startswith("--parent-pid="):
            continue
        out.append(arg)
    return out


def print_status() -> int:
    cfg = load_config()
    target = next_shutdown_at(cfg)
    payload = {
        "enabled": bool(cfg.get("enabled")),
        "time": cfg.get("time"),
        "daily": bool(cfg.get("daily")),
        "countdown": cfg.get("countdown"),
        "dryRun": bool(cfg.get("dryRun")),
        "next": target.strftime("%Y-%m-%d %H:%M") if target else "",
        "msp": {
            "available": _HAS_MSP,
            "enabled": bool(cfg.get("msp", True)),
            "node": MspBridge.NODE_ID,
            "tool": MspBridge.TOOL_NAME,
        },
    }
    print(json.dumps(payload, ensure_ascii=False))
    return 0


def run_app(parent_pid: int = 0, preview: bool = False, dry_run: bool = False) -> int:
    app = QApplication(qt_argv(sys.argv))
    cfg = load_config()
    scheduler = ShutdownScheduler(cfg, force_dry_run=dry_run)

    # ── MSP 节点：对外只提供 shutdown 一个工具 ──────────────
    bridge = MspBridge()
    bridge.shutdown_requested.connect(
        lambda secs, reason: scheduler.show_warning(secs, reason))
    if cfg.get("msp", True):
        bridge.start(_clamp_int(cfg.get("countdown"), 5, 300, DEFAULT_COUNTDOWN))
    else:
        print("[autoshutdown] 配置里关闭了 MSP，节点不启动", file=sys.stderr)
    app.aboutToQuit.connect(bridge.stop)

    if preview:
        QTimer.singleShot(300, scheduler.preview)

    if parent_pid > 0:
        # 宿主没了就自己退出
        guard = QTimer()
        guard.setInterval(2000)
        guard.timeout.connect(lambda: (QApplication.quit() if not pid_alive(parent_pid) else None))
        guard.start()

    return app.exec()


def main() -> int:
    # 日志统一用 UTF-8，避免中文在 GBK 控制台/重定向时报 UnicodeEncodeError
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")
        except (AttributeError, ValueError):
            pass

    if "--status" in sys.argv:
        return print_status()
    return run_app(
        parent_pid=parse_parent_pid(sys.argv),
        preview="--preview" in sys.argv,
        dry_run="--dry-run" in sys.argv,
    )


if __name__ == "__main__":
    sys.exit(main())