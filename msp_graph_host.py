"""把 msp-graph（MSP 节点网络可视化）跑在启动器里。

做法：
  1. 在 `tools/mspgraph/` 里放了一份 msp-graph 的 HTML 实现（只读可视化，零第三方依赖）；
  2. 这里生成一份 agent 配置，数据源指向 MSP 的节点声明目录 `~/.msp/nodes`；
  3. 用空闲端口起 `server.py --role agent`，等 `/api/health` 通了再通知 QML；
  4. 「MSP 管理」页用 WebEngineView 嵌这个本地页面。

为什么用 agent 角色：它会扫本机声明目录，正好能看到我们自己的 MSP 节点
（比如自动关机插件的 `autoshutdown`），又不需要任何入站端口。
"""
from __future__ import annotations

import json
import logging
import os
import socket
import subprocess
import sys
from pathlib import Path

from PySide6.QtCore import Property, QObject, QTimer, Signal, Slot
from PySide6.QtNetwork import QNetworkAccessManager, QNetworkReply, QNetworkRequest
from PySide6.QtCore import QUrl

CREATE_NO_WINDOW = 0x08000000 if os.name == "nt" else 0


class MspGraphHost(QObject):
    """托管 msp-graph 的本地服务，并把地址暴露给 QML。"""

    stateChanged = Signal()

    def __init__(self, tool_dir: Path, config_dir: Path,
                 nodes_dir: Path, plugins_dir: Path | None = None,
                 parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._tool_dir = Path(tool_dir)
        self._config_dir = Path(config_dir)
        self._nodes_dir = Path(nodes_dir)
        self._plugins_dir = Path(plugins_dir) if plugins_dir else None
        self._config_path = self._config_dir / "mspgraph-agent.json"
        self._overlay_path = self._config_dir / "mspgraph-overlay.json"
        self._log_path = self._config_dir / "mspgraph-agent.log"

        self._proc: subprocess.Popen | None = None
        self._port: int = 0
        self._url: str = ""
        self._status: str = "未启动"
        self._node_api_json: str = "{}"
        self._tries: int = 0
        self._job = None

        self._manager = QNetworkAccessManager(self)
        self._poll = QTimer(self)
        self._poll.setInterval(200)
        self._poll.timeout.connect(self._check_health)

    # ── 给 QML 读的属性 ────────────────────────────────────
    @Property(str, notify=stateChanged)
    def url(self) -> str:
        return self._url

    @Property(bool, notify=stateChanged)
    def ready(self) -> bool:
        return bool(self._url)

    @Property(str, notify=stateChanged)
    def status(self) -> str:
        return self._status

    @Property(str, constant=True)
    def nodeApiJson(self) -> str:
        """节点能力清单（工具 / 信号的详细说明），供节点详情页注入。"""
        return self._node_api_json

    @Property(str, constant=True)
    def nodesPath(self) -> str:
        return str(self._nodes_dir)

    # ── 启动 / 停止 ───────────────────────────────────────
    @Slot(result=bool)
    def start(self) -> bool:
        if self._proc is not None and self._proc.poll() is None:
            return True

        server = self._tool_dir / "server.py"
        if not server.is_file():
            self._set_status("可视化文件缺失（tools/mspgraph）")
            return False

        port = self._free_port()
        if port is None:
            self._set_status("没有可用端口")
            return False

        if not self._write_config(port):
            self._set_status("写配置失败")
            return False

        try:
            self._config_dir.mkdir(parents=True, exist_ok=True)
            log = open(self._log_path, "a", encoding="utf-8")
            self._proc = subprocess.Popen(
                [sys.executable, str(server), "--role", "agent",
                 "--config", str(self._config_path),
                 "--host", "127.0.0.1", "--port", str(port)],
                cwd=str(self._tool_dir),
                stdout=log, stderr=log,
                creationflags=CREATE_NO_WINDOW,
            )
        except OSError as exc:
            self._set_status(f"启动失败：{exc}")
            return False

        # 启动器被强杀（任务管理器 / 崩溃）时 aboutToQuit 不会触发，
        # 用 Job 对象把子进程绑在启动器上：句柄一关，系统自动收掉整棵进程树。
        self._job = self._create_kill_on_close_job(self._proc.pid)

        self._port = port
        self._tries = 0
        logging.getLogger('launcher.mspgraph').info('可视化服务启动：pid=%s port=%s', self._proc.pid, port)
        self._set_status("正在启动可视化…")
        self._poll.start()
        return True

    @Slot()
    def stop(self) -> None:
        self._poll.stop()
        proc, self._proc = self._proc, None
        self._url = ""
        if proc is None:
            self._set_status("已停止")
            return
        if proc.poll() is None:
            self._kill_tree(proc.pid)
        self._set_status("已停止")

    @Slot(result=bool)
    def restart(self) -> bool:
        self.stop()
        return self.start()

    # ── 内部 ──────────────────────────────────────────────
    def _set_status(self, text: str) -> None:
        if self._status != text:
            self._status = text
            self.stateChanged.emit()

    @staticmethod
    def _free_port() -> int | None:
        try:
            with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
                sock.bind(("127.0.0.1", 0))
                return int(sock.getsockname()[1])
        except OSError:
            return None

    def _write_config(self, port: int) -> bool:
        try:
            self._nodes_dir.mkdir(parents=True, exist_ok=True)
        except OSError:
            pass
        self._write_overlay()
        cfg = {
            "site": "classroom",
            "device": "launcher",
            "listen": f"127.0.0.1:{port}",
            "interval": 5,
            "sources": [
                {"name": "本机 MSP 节点", "type": "dir", "path": str(self._nodes_dir)},
            ],
            "overlay": str(self._overlay_path),
            "probe": {"enabled": True, "timeout": 0.8},
            "stale_after": 60,
            # 节点退出后声明文件会保留（见 schedule 的 teardown），
            # 这里把移除阈值放长，让它在图上以「离线」身份留着，而不是直接消失。
            "remove_after": 604800,
            "edge_clique_max": 8,
        }
        try:
            self._config_dir.mkdir(parents=True, exist_ok=True)
            self._config_path.write_text(
                json.dumps(cfg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            return True
        except OSError:
            return False

    def _write_overlay(self) -> None:
        """从插件清单生成展示用的 overlay：节点名、角色、简介、工具列表。

        声明文件里只有 node_id / endpoint / timestamp，不含"这个节点提供哪些工具"，
        而 msp-graph 的 overlay 支持覆盖展示字段（含 tools），所以在这里补上。
        数据源是各插件 plugin.json 里的 `msp` 段，插件自己声明，启动器汇总。
        """
        nodes: list[dict] = []
        if self._plugins_dir is not None and self._plugins_dir.is_dir():
            for child in sorted(self._plugins_dir.iterdir(), key=lambda p: p.name.lower()):
                manifest_path = child / "plugin.json"
                if not manifest_path.is_file():
                    continue
                try:
                    manifest = json.loads(manifest_path.read_text(encoding="utf-8-sig"))
                except (OSError, json.JSONDecodeError):
                    continue
                msp = manifest.get("msp") or {}
                node_id = str(msp.get("node") or "").strip()
                if not node_id:
                    continue
                tools = [str(t) for t in (msp.get("tools") or []) if str(t).strip()]
                nodes.append({
                    "node_id": node_id,
                    "label": str(manifest.get("name") or node_id),
                    "role": "启动器插件",
                    "description": str(manifest.get("description") or ""),
                    "tools": tools,
                })
        payload = {"nodes": nodes}
        # 顺带刷新节点能力清单（工具/信号的详细说明，供详情页注入）
        try:
            from node_api import to_json

            self._node_api_json = to_json(self._plugins_dir) if self._plugins_dir else "{}"
        except Exception as exc:  # noqa: BLE001
            logging.getLogger('launcher.mspgraph').warning('生成节点能力清单失败：%s', exc)
        try:
            self._config_dir.mkdir(parents=True, exist_ok=True)
            self._overlay_path.write_text(
                json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        except OSError:
            pass

    def _check_health(self) -> None:
        if self._proc is None or self._proc.poll() is not None:
            self._poll.stop()
            logging.getLogger('launcher.mspgraph').error('可视化服务意外退出')
            self._set_status("可视化服务退出了，看看 config/mspgraph-agent.log")
            return
        self._tries += 1
        if self._tries > 50:        # 10 秒还没起来就当作失败
            self._poll.stop()
            self._set_status("启动超时，看看 config/mspgraph-agent.log")
            return

        request = QNetworkRequest(QUrl(f"http://127.0.0.1:{self._port}/api/health"))
        reply = self._manager.get(request)
        reply.finished.connect(lambda: self._on_health(reply))

    def _on_health(self, reply: QNetworkReply) -> None:
        ok = reply.error() == QNetworkReply.NetworkError.NoError
        reply.deleteLater()
        if not ok:
            return                      # 还没起来，等下一次轮询
        self._poll.stop()
        self._url = f"http://127.0.0.1:{self._port}/"
        logging.getLogger('launcher.mspgraph').info('可视化服务就绪：%s', self._url)
        self._set_status("就绪")
        self.stateChanged.emit()

    @staticmethod
    def _kill_tree(pid: int) -> None:
        if os.name == "nt":
            try:
                subprocess.run(["taskkill", "/PID", str(pid), "/T", "/F"],
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                               creationflags=CREATE_NO_WINDOW, timeout=10)
                return
            except (OSError, subprocess.TimeoutExpired):
                pass
        try:
            os.kill(pid, 15)
        except OSError:
            pass

    # ── Windows Job 对象：父进程崩了也带走子进程 ──────────────
    _JOB = None

    @classmethod
    def _create_kill_on_close_job(cls, pid: int):
        """把 pid 放进一个 KILL_ON_JOB_CLOSE 的 Job。

        返回 Job 句柄（必须一直持有）；关掉句柄时系统会杀掉 Job 里的所有进程，
        进程退出时句柄自然关闭，所以能兜住"启动器被强杀"的情况。
        """
        if os.name != "nt":
            return None
        try:
            import ctypes
            from ctypes import wintypes

            kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)

            class IO_COUNTERS(ctypes.Structure):
                _fields_ = [
                    ("ReadOperationCount", ctypes.c_ulonglong),
                    ("WriteOperationCount", ctypes.c_ulonglong),
                    ("OtherOperationCount", ctypes.c_ulonglong),
                    ("ReadTransferCount", ctypes.c_ulonglong),
                    ("WriteTransferCount", ctypes.c_ulonglong),
                    ("OtherTransferCount", ctypes.c_ulonglong),
                ]

            class BASIC_LIMIT(ctypes.Structure):
                _fields_ = [
                    ("PerProcessUserTimeLimit", ctypes.c_int64),
                    ("PerJobUserTimeLimit", ctypes.c_int64),
                    ("LimitFlags", ctypes.c_uint32),
                    ("MinimumWorkingSetSize", ctypes.c_size_t),
                    ("MaximumWorkingSetSize", ctypes.c_size_t),
                    ("ActiveProcessLimit", ctypes.c_uint32),
                    ("Affinity", ctypes.c_size_t),
                    ("PriorityClass", ctypes.c_uint32),
                    ("SchedulingClass", ctypes.c_uint32),
                ]

            class EXTENDED_LIMIT(ctypes.Structure):
                _fields_ = [
                    ("BasicLimitInformation", BASIC_LIMIT),
                    ("IoInfo", IO_COUNTERS),
                    ("ProcessMemoryLimit", ctypes.c_size_t),
                    ("JobMemoryLimit", ctypes.c_size_t),
                    ("PeakProcessMemoryUsed", ctypes.c_size_t),
                    ("PeakJobMemoryUsed", ctypes.c_size_t),
                ]

            JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE = 0x2000
            JobObjectExtendedLimitInformation = 9
            PROCESS_SET_QUOTA = 0x0100
            PROCESS_TERMINATE = 0x0001

            job = kernel32.CreateJobObjectW(None, None)
            if not job:
                return None
            info = EXTENDED_LIMIT()
            info.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
            if not kernel32.SetInformationJobObject(
                    job, JobObjectExtendedLimitInformation,
                    ctypes.byref(info), ctypes.sizeof(info)):
                kernel32.CloseHandle(job)
                return None
            handle = kernel32.OpenProcess(
                PROCESS_SET_QUOTA | PROCESS_TERMINATE, False, int(pid))
            if not handle:
                kernel32.CloseHandle(job)
                return None
            ok = kernel32.AssignProcessToJobObject(job, handle)
            kernel32.CloseHandle(handle)
            if not ok:
                kernel32.CloseHandle(job)
                return None
            return job
        except (OSError, AttributeError, ValueError):
            return None

