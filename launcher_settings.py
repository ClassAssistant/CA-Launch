"""启动器自身的设置（与插件无关）。

存 `launcher/config/launcher.json`：

    {
      "autoStart": false,      # 开机自启动（写 HKCU\\...\\Run）
      "startToTray": true      # 启动后有自启动插件就直接进托盘
    }

开机自启动写的是注册表当前用户 RUN 键，不需要管理员权限：

    HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run
        ClassAssistantLauncher = "pythonw.exe" "main.py"
"""
from __future__ import annotations

import json
import os
import sys
from pathlib import Path

from PySide6.QtCore import QObject, Property, Signal, Slot

RUN_KEY = r"Software\Microsoft\Windows\CurrentVersion\Run"
RUN_VALUE = "ClassAssistantLauncher"


class LauncherSettings(QObject):
    """启动器设置：开机自启动 + 启动后是否进托盘。"""

    changed = Signal()

    def __init__(self, path: Path, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._path = Path(path)
        self._auto_start = False
        self._start_to_tray = True
        self._load()

    # ── 读写 ──────────────────────────────────────────────
    def _load(self) -> None:
        data = {}
        try:
            raw = json.loads(self._path.read_text(encoding="utf-8-sig"))
            if isinstance(raw, dict):
                data = raw
        except (OSError, json.JSONDecodeError):
            data = {}
        # 以注册表为准：文件里的 autoStart 可能被用户手动改过注册表而失效
        self._auto_start = self._read_run_key()
        self._start_to_tray = bool(data.get("startToTray", True))

    def _save(self) -> None:
        try:
            self._path.parent.mkdir(parents=True, exist_ok=True)
            payload = {
                "autoStart": bool(self._auto_start),
                "startToTray": bool(self._start_to_tray),
            }
            tmp = self._path.with_suffix(".json.tmp")
            tmp.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
                           encoding="utf-8")
            tmp.replace(self._path)
        except OSError:
            pass
        self.changed.emit()

    # ── 注册表（开机自启动）───────────────────────────────
    @staticmethod
    def _command() -> str:
        """写进注册表的命令行：用 pythonw 启动 main.py，不带控制台窗口。"""
        base = Path(__file__).resolve().parent
        exe = base / ".venv" / "Scripts" / "pythonw.exe"
        if not exe.exists():
            exe = Path(sys.executable)
        return f'"{exe}" "{base / "main.py"}"'

    def _read_run_key(self) -> bool:
        if os.name != "nt":
            return False
        try:
            import winreg

            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, RUN_KEY) as key:
                try:
                    value, _ = winreg.QueryValueEx(key, RUN_VALUE)
                except FileNotFoundError:
                    return False
            return bool(value)
        except OSError:
            return False

    def _write_run_key(self, enable: bool) -> bool:
        if os.name != "nt":
            return False
        try:
            import winreg

            with winreg.CreateKey(winreg.HKEY_CURRENT_USER, RUN_KEY) as key:
                if enable:
                    winreg.SetValueEx(key, RUN_VALUE, 0, winreg.REG_SZ, self._command())
                else:
                    try:
                        winreg.DeleteValue(key, RUN_VALUE)
                    except FileNotFoundError:
                        pass
            return True
        except OSError as exc:
            print(f"[launcher] 写注册表失败：{exc}", file=sys.stderr)
            return False

    # ── 属性（QML 读）─────────────────────────────────────
    @Property(bool, notify=changed)
    def autoStart(self) -> bool:
        return self._auto_start

    @Property(bool, notify=changed)
    def startToTray(self) -> bool:
        return self._start_to_tray

    @Property(str, constant=True)
    def autoStartCommand(self) -> str:
        return self._command()

    # ── 槽（QML 写）───────────────────────────────────────
    @Slot(bool, result=bool)
    def setAutoStart(self, enabled: bool) -> bool:
        enabled = bool(enabled)
        if enabled and not self._write_run_key(True):
            return False
        if not enabled:
            self._write_run_key(False)
        self._auto_start = enabled
        self._save()
        return True

    @Slot(bool, result=bool)
    def setStartToTray(self, enabled: bool) -> bool:
        self._start_to_tray = bool(enabled)
        self._save()
        return True

    @Slot()
    def refresh(self) -> None:
        """外部改过注册表时重新读一次。"""
        self._auto_start = self._read_run_key()
        self.changed.emit()
