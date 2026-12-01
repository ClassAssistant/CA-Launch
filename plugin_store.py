"""已安装插件的目录扫描、宿主侧接口，以及插件设置页的本地托管服务。

插件目录约定（`plugins/<id>/`）：

    plugin.json         清单（必需）
    <entry>             可执行入口，目前支持 Python 脚本
    settings/...        设置页资源（settings.type = "html" 时）
    config.json         插件自己的配置（宿主只负责读写这个文件）

`plugin.json` 字段：

    id          必填，必须与目录名一致，[a-z0-9_-]+
    name        必填，显示名
    version     可选
    author      可选
    description 可选
    icon        可选，相对插件目录的图片路径
    runtime     可选，默认 "python"
    entry       必填，相对插件目录的入口文件
    settings    { "type": "html" | "native", "entry": "...", "title": "..." }
                html：宿主托管 settings.entry，在标签页里打开
                native：插件自带设置界面（本期只登记，不实现跳转）
    tags        可选，字符串数组

设置页的托管方式：启动器在 **127.0.0.1 的随机端口**上起一个只读本地服务，
把插件目录里的设置页原样发出去；页面与接口同源，插件作者直接 fetch 即可：

    GET  /api/read?plugin=<id>        → 配置 JSON
    POST /api/write?plugin=<id>       → {"ok": true}（body 是配置 JSON）
    POST /api/run?plugin=<id>         → {"ok": true}
    POST /api/stop?plugin=<id>        → {"ok": true}
    GET  /<id>/<相对路径>              → 插件目录里的文件

只监听回环地址、随机端口，不对外网暴露；配置内容不含敏感信息。
"""
from __future__ import annotations

import json
import logging
import os
import subprocess
import sys
import threading
from functools import partial
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, unquote, urlparse

from PySide6.QtCore import QObject, QUrl, Slot

CONFIG_NAME = "config.json"
CREATE_NO_WINDOW = 0x08000000 if os.name == "nt" else 0

logger = logging.getLogger('launcher.plugins')

_MIME = {
    ".html": "text/html; charset=utf-8",
    ".htm": "text/html; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".mjs": "text/javascript; charset=utf-8",
    ".json": "application/json; charset=utf-8",
    ".svg": "image/svg+xml",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".webp": "image/webp",
    ".gif": "image/gif",
    ".ico": "image/x-icon",
    ".woff": "font/woff",
    ".woff2": "font/woff2",
    ".ttf": "font/ttf",
}

# ================================================================
#  设置页的本地服务
# ================================================================
class _PluginRequestHandler(BaseHTTPRequestHandler):
    server_version = "ClassHubPluginHost/1.0"
    protocol_version = "HTTP/1.1"

    def __init__(self, *args, store, **kwargs) -> None:  # noqa: D401
        self._store: "PluginStore" = store
        super().__init__(*args, **kwargs)

    # 不往控制台刷访问日志
    def log_message(self, fmt, *args) -> None:  # noqa: A003
        pass

    # ── 响应工具 ──────────────────────────────────────────
    def _send(self, code: int, body: bytes = b"", mime: str = "text/plain; charset=utf-8") -> None:
        try:
            self.send_response(code)
            self.send_header("Content-Type", mime)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            if body:
                self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def _send_json(self, payload) -> None:
        self._send(200, json.dumps(payload, ensure_ascii=False).encode("utf-8"),
                   "application/json; charset=utf-8")

    # ── 路由 ──────────────────────────────────────────────
    def do_GET(self) -> None:  # noqa: N802
        parsed = urlparse(self.path)
        path = unquote(parsed.path)
        if path.startswith("/api/"):
            self._api(path[len("/api/"):], parse_qs(parsed.query), "")
        else:
            self._file(path)

    def do_POST(self) -> None:  # noqa: N802
        parsed = urlparse(self.path)
        path = unquote(parsed.path)
        if not path.startswith("/api/"):
            self._send(404)
            return
        try:
            length = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            length = 0
        body = self.rfile.read(length).decode("utf-8", "replace") if length else ""
        self._api(path[len("/api/"):], parse_qs(parsed.query), body)

    # ── 接口 ──────────────────────────────────────────────
    def _api(self, action: str, query: dict, body: str) -> None:
        plugin_id = (query.get("plugin") or [""])[0]
        if action == "read":
            self._send(200, self._store.readSettings(plugin_id).encode("utf-8"),
                       "application/json; charset=utf-8")
        elif action == "write":
            self._send_json({"ok": self._store.writeSettings(plugin_id, body)})
        elif action == "run":
            self._send_json({"ok": self._store.runPlugin(plugin_id)})
        elif action == "stop":
            self._send_json({"ok": self._store.stopPlugin(plugin_id)})
        else:
            self._send(404)

    # ── 静态文件 ──────────────────────────────────────────
    def _file(self, path: str) -> None:
        parts = [p for p in path.split("/") if p not in ("", ".", "..")]
        if len(parts) < 2:
            self._send(404)
            return

        plugin_id = parts[0]
        plugin_dir = self._store.plugin_dir(plugin_id)
        if plugin_dir is None:
            self._send(404)
            return

        target = (plugin_dir / "/".join(parts[1:])).resolve()
        try:
            inside = target.is_relative_to(plugin_dir.resolve())
        except AttributeError:                      # Python < 3.9
            inside = str(target).startswith(str(plugin_dir.resolve()))
        if not inside or not target.is_file():
            self._send(404)
            return

        try:
            data = target.read_bytes()
        except OSError:
            self._send(404)
            return

        mime = _MIME.get(target.suffix.lower(), "application/octet-stream")
        self._send(200, data, mime)


def start_plugin_server(store: "PluginStore") -> tuple[str, ThreadingHTTPServer]:
    """在 127.0.0.1 的随机端口起服务，返回 (base_url, server)。"""
    handler = partial(_PluginRequestHandler, store=store)
    httpd = ThreadingHTTPServer(("127.0.0.1", 0), handler)
    httpd.daemon_threads = True
    threading.Thread(target=httpd.serve_forever, name="plugin-http", daemon=True).start()
    port = httpd.server_address[1]
    return f"http://127.0.0.1:{port}", httpd


# ================================================================
#  插件仓库
# ================================================================
class PluginStore(QObject):
    """扫描 `plugins/` 并把结果以 JSON 提供给 QML。"""

    def __init__(self, plugins_dir: Path, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._dir = Path(plugins_dir)
        self._base_url: str = ""
        self._procs: dict[str, subprocess.Popen] = {}
        # 独立设置页进程（native 类型插件单独开窗口）
        self._settings_procs: dict[str, subprocess.Popen] = {}

    def set_base_url(self, base_url: str) -> None:
        self._base_url = base_url.rstrip("/")

    # ── 路径 ──────────────────────────────────────────────
    def plugin_dir(self, plugin_id: str) -> Path | None:
        """只允许访问 plugins/ 下的直属子目录，挡掉 ../ 之类的路径。"""
        if not plugin_id or "/" in plugin_id or "\\" in plugin_id or plugin_id in (".", ".."):
            return None
        path = self._dir / plugin_id
        return path if path.is_dir() else None

    # ── 内部 ──────────────────────────────────────────────
    def _manifest(self, plugin_dir: Path) -> dict:
        try:
            data = json.loads((plugin_dir / "plugin.json").read_text(encoding="utf-8"))
            return data if isinstance(data, dict) else {}
        except (OSError, json.JSONDecodeError):
            return {}

    def _is_running(self, plugin_id: str) -> bool:
        proc = self._procs.get(plugin_id)
        return proc is not None and proc.poll() is None

    @staticmethod
    def _entry(manifest: dict) -> str:
        return str(manifest.get("entry") or "").strip()

    # ── 给 QML 用的接口 ────────────────────────────────────
    @Slot(result=str)
    def listJson(self) -> str:
        """返回已安装插件数组（JSON 字符串）。坏清单也会列出来，带 error 字段。"""
        items: list[dict] = []
        if self._dir.is_dir():
            for child in sorted(self._dir.iterdir(), key=lambda p: p.name.lower()):
                if not child.is_dir() or child.name.startswith("."):
                    continue

                manifest = self._manifest(child)
                error = ""
                pid = str(manifest.get("id") or child.name)
                name = str(manifest.get("name") or child.name)
                entry = self._entry(manifest)

                if not manifest:
                    error = "plugin.json 缺失或不是合法 JSON"
                elif not entry:
                    error = "缺少 entry 字段"
                elif not (child / entry).is_file():
                    error = f"找不到入口文件 {entry}"
                elif pid != child.name:
                    error = f"清单 id（{pid}）与目录名（{child.name}）不一致"

                settings = manifest.get("settings") or {}
                stype = str(settings.get("type") or "")
                sentry = str(settings.get("entry") or "")
                has_settings = stype == "html" and bool(sentry) and (child / sentry).is_file()
                # 原生设置页：插件自己开窗口，启动器只管把它拉起来
                native_settings = stype == "native"

                icon_rel = str(manifest.get("icon") or "")
                icon_url = ""
                if icon_rel and (child / icon_rel).is_file():
                    icon_url = QUrl.fromLocalFile(str(child / icon_rel)).toString()

                items.append({
                    "id": pid,
                    "name": name,
                    "version": str(manifest.get("version") or ""),
                    "author": str(manifest.get("author") or ""),
                    "description": str(manifest.get("description") or ""),
                    "iconUrl": icon_url,
                    "dir": str(child),
                    "entry": entry,
                    "runtime": str(manifest.get("runtime") or "python"),
                    "settingsType": stype,
                    "settingsTitle": str(settings.get("title") or name),
                    "hasSettings": has_settings,
                    "nativeSettings": native_settings,
                    "tags": manifest.get("tags") or [],
                    "running": self._is_running(pid),
                    "error": error,
                })
        return json.dumps(items, ensure_ascii=False)

    @Slot(str, result=str)
    def settingsUrl(self, plugin_id: str) -> str:
        """插件 HTML 设置页的地址（由本地服务托管）。"""
        if not self._base_url:
            return ""
        plugin_dir = self.plugin_dir(plugin_id)
        if plugin_dir is None:
            return ""
        settings = self._manifest(plugin_dir).get("settings") or {}
        if str(settings.get("type") or "") != "html":
            return ""
        entry = str(settings.get("entry") or "").lstrip("/").replace("\\", "/")
        if not entry or not (plugin_dir / entry).is_file():
            return ""
        return f"{self._base_url}/{plugin_id}/{entry}"

    # ── 配置读写 ──────────────────────────────────────────
    @Slot(str, result=str)
    def readSettings(self, plugin_id: str) -> str:
        plugin_dir = self.plugin_dir(plugin_id)
        if plugin_dir is None:
            return "{}"
        try:
            text = (plugin_dir / CONFIG_NAME).read_text(encoding="utf-8-sig")
            json.loads(text)
            return text
        except (OSError, json.JSONDecodeError):
            return "{}"

    @Slot(str, str, result=bool)
    def writeSettings(self, plugin_id: str, data: str) -> bool:
        plugin_dir = self.plugin_dir(plugin_id)
        if plugin_dir is None:
            return False
        try:
            parsed = json.loads(data)
        except (TypeError, json.JSONDecodeError):
            return False
        if not isinstance(parsed, dict):
            return False

        # 与已有配置合并：设置页只提交它认识的字段，其余（如 last_modified）保留
        existing: dict = {}
        try:
            loaded = json.loads((plugin_dir / CONFIG_NAME).read_text(encoding="utf-8-sig"))
            if isinstance(loaded, dict):
                existing = loaded
        except (OSError, json.JSONDecodeError):
            existing = {}
        merged = {**existing, **parsed}

        try:
            target = plugin_dir / CONFIG_NAME
            tmp = target.with_suffix(".json.tmp")
            tmp.write_text(json.dumps(merged, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            tmp.replace(target)
            return True
        except OSError:
            return False

    # ── 进程 ──────────────────────────────────────────────
    @Slot(str, result=bool)
    def openNativeSettings(self, plugin_id: str) -> bool:
        """打开「独立设置页」类型插件的设置窗口。

        和 runPlugin 的区别：
          · 只跑设置入口（清单里 settings.args，例如 --settings），不跑主程序；
          · 不传 --parent-pid（这类插件自己管主循环）；
          · 同一插件的设置窗口已经开着就不再开第二个。
        """
        plugin_dir = self.plugin_dir(plugin_id)
        if plugin_dir is None:
            return False

        manifest = self._manifest(plugin_dir)
        settings = (manifest.get('settings') or {})
        if str(settings.get('type') or '') != 'native':
            logger.warning('插件 %s 不是独立设置页类型，忽略', plugin_id)
            return False

        proc = self._settings_procs.get(plugin_id)
        if proc is not None:
            if proc.poll() is None:
                return True
            self._settings_procs.pop(plugin_id, None)

        entry = str(settings.get('entry') or self._entry(manifest) or '')
        target = plugin_dir / entry
        if not entry or not target.is_file():
            return False
        args = settings.get('args') or []
        if not isinstance(args, list):
            args = []

        try:
            new_proc = subprocess.Popen(
                [sys.executable, str(target)] + [str(a) for a in args],
                cwd=str(plugin_dir),
                creationflags=CREATE_NO_WINDOW,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        except OSError:
            return False
        self._settings_procs[plugin_id] = new_proc
        logger.info('打开独立设置页：%s（pid=%s）', plugin_id, new_proc.pid)
        return True

    @Slot(str, result=bool)
    def runPlugin(self, plugin_id: str) -> bool:
        plugin_dir = self.plugin_dir(plugin_id)
        if plugin_dir is None:
            return False
        if self._is_running(plugin_id):
            return True

        manifest = self._manifest(plugin_dir)
        entry = self._entry(manifest)
        target = plugin_dir / entry
        if not entry or not target.is_file():
            return False

        if str(manifest.get("runtime") or "python") != "python":
            return False

        try:
            cmd = [sys.executable, str(target)]
            # 自带主循环的第三方程序不一定认识 --parent-pid，清单里可以关掉
            if manifest.get("parentPid", True):
                cmd += ["--parent-pid", str(os.getpid())]
            proc = subprocess.Popen(
                cmd,
                cwd=str(plugin_dir),
                creationflags=CREATE_NO_WINDOW,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        except OSError:
            return False
        self._procs[plugin_id] = proc
        logger.info('插件已启动：%s（pid=%s）', plugin_id, proc.pid)
        return True

    @staticmethod
    def _kill_tree(pid: int) -> None:
        """结束整棵进程树。

        venv 的 python.exe 是个启动器（255 KB），启动时会再拉起真正的解释器；
        只 terminate 启动器会留下真正在跑的插件，所以必须用 taskkill /T。
        """
        if os.name == "nt":
            try:
                subprocess.run(
                    ["taskkill", "/PID", str(pid), "/T", "/F"],
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                    creationflags=CREATE_NO_WINDOW, timeout=10,
                )
                return
            except (OSError, subprocess.TimeoutExpired):
                pass
        try:
            os.kill(pid, 15)
        except OSError:
            pass

    @Slot(str, result=bool)
    def stopPlugin(self, plugin_id: str) -> bool:
        proc = self._procs.get(plugin_id)
        if proc is None:
            return False
        if proc.poll() is not None:      # 已经自己退出了，清掉记录
            self._procs.pop(plugin_id, None)
            return False

        self._kill_tree(proc.pid)
        try:
            proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            try:
                proc.kill()
            except OSError:
                pass
        self._procs.pop(plugin_id, None)
        logger.info('插件已停止：%s', plugin_id)
        return True

    @Slot(str, result=bool)
    def isRunning(self, plugin_id: str) -> bool:
        return self._is_running(plugin_id)

    @Slot()
    def stopAll(self) -> None:
        """关掉所有由本进程拉起的插件（启动器退出时调用）。"""
        for plugin_id in list(self._procs.keys()):
            self.stopPlugin(plugin_id)
        # 独立设置页窗口也一起收掉，避免启动器退出后还留着
        for plugin_id in list(self._settings_procs.keys()):
            proc = self._settings_procs.pop(plugin_id, None)
            if proc is not None and proc.poll() is None:
                self._kill_tree(proc.pid)