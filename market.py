"""插件市场客户端：从 Cloudflare 上的索引拉插件列表，下载 / 校验 / 安装。

数据来源：
    https://dl.raspiserve.top/index/marketplace.json    （R2，主）
    https://gitee.com/class-assistant-update/ca-plugin-market  （镜像，包下载备用）

安装流程：下载 zip → 校验 sha256 → 检查包结构 → 解压到 plugins/<id>/。
下载和安装都在后台线程里做，UI 只轮询 stateJson。
"""
from __future__ import annotations

import hashlib
import io
import json
import logging
import shutil
import tempfile
import threading
import urllib.error
import urllib.request
import zipfile
from pathlib import Path

from PySide6.QtCore import Property, QObject, Signal, Slot

INDEX_URL = 'https://dl.raspiserve.top/index/marketplace.json'
UA = 'CA-Launcher-Market/1.0'
TIMEOUT = 60


def _get(url: str) -> bytes:
    req = urllib.request.Request(url, headers={'User-Agent': UA})
    with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
        return resp.read()


class Market(QObject):
    """插件市场：索引拉取 + 安装。"""

    changed = Signal()

    def __init__(self, plugins, plugins_dir: str, index_url: str = INDEX_URL,
                 parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._plugins = plugins
        self._plugins_dir = Path(plugins_dir)
        self._index_url = index_url
        self._loading = False
        self._error = ''
        self._updated = ''
        self._entries: list[dict] = []
        self._installing: dict[str, str] = {}
        self._lock = threading.Lock()

    # ── 给 QML 读 ─────────────────────────────────────────
    @Property(str, notify=changed)
    def stateJson(self) -> str:
        with self._lock:
            entries = [dict(e) for e in self._entries]
            loading = self._loading
            error = self._error
            updated = self._updated
            installing = dict(self._installing)

        installed = {}
        try:
            for item in json.loads(self._plugins.listJson()):
                installed[item.get('id')] = str(item.get('version') or '')
        except (ValueError, TypeError):
            pass

        rows = []
        for entry in entries:
            pid = str(entry.get('id') or '')
            current = installed.get(pid, '')
            rows.append({
                'id': pid,
                'name': entry.get('name') or pid,
                'version': str(entry.get('version') or ''),
                'summary': entry.get('summary') or '',
                'author': entry.get('author') or '',
                'tags': entry.get('tags') or [],
                'size': entry.get('size') or 0,
                'installed': current,
                'update': bool(current) and current != str(entry.get('version') or ''),
                'status': installing.get(pid, ''),
            })
        return json.dumps({
            'loading': loading,
            'error': error,
            'updated': updated,
            'plugins': rows,
        }, ensure_ascii=False)

    # ── 拉索引 ────────────────────────────────────────────
    @Slot()
    def refresh(self) -> None:
        if self._loading:
            return
        self._set_loading(True, '')
        threading.Thread(target=self._refresh_worker, daemon=True).start()

    def _refresh_worker(self) -> None:
        try:
            doc = json.loads(_get(self._index_url).decode('utf-8-sig'))
            plugins = doc.get('plugins') if isinstance(doc, dict) else None
            if not isinstance(plugins, list):
                raise ValueError('索引格式不对（缺少 plugins 数组）')
            with self._lock:
                self._entries = plugins
                self._updated = str(doc.get('updated') or '')
            logging.getLogger('launcher.market').info('插件索引已更新：%d 个插件', len(plugins))
            self._set_loading(False, '')
        except (urllib.error.URLError, OSError, ValueError) as exc:
            logging.getLogger('launcher.market').warning('拉取插件索引失败：%s', exc)
            self._set_loading(False, f'连不上插件市场：{exc}')

    def _set_loading(self, loading: bool, error: str) -> None:
        with self._lock:
            self._loading = loading
            self._error = error
        self.changed.emit()

    # ── 安装 ──────────────────────────────────────────────
    @Slot(str)
    def install(self, plugin_id: str) -> None:
        with self._lock:
            entry = next((e for e in self._entries if e.get('id') == plugin_id), None)
            if entry is None or plugin_id in self._installing:
                return
            self._installing[plugin_id] = '准备下载…'
        self.changed.emit()
        threading.Thread(target=self._install_worker, args=(plugin_id, dict(entry)),
                         daemon=True).start()

    def _install_worker(self, plugin_id: str, entry: dict) -> None:
        try:
            urls = []
            package = entry.get('package') or {}
            if package.get('url'):
                urls.append(package['url'])
            for mirror in entry.get('mirrors') or []:
                if mirror.get('url'):
                    urls.append(mirror['url'])
            if not urls:
                raise ValueError('索引里没有下载地址')

            self._set_progress(plugin_id, '下载中…')
            data = self._download(urls)

            expect = str(entry.get('sha256') or '').lower()
            if expect:
                actual = hashlib.sha256(data).hexdigest()
                if actual != expect:
                    raise ValueError(f'sha256 不匹配（期望 {expect[:12]}…，实际 {actual[:12]}…）')

            self._set_progress(plugin_id, '解压中…')
            self._extract(plugin_id, data)
            logging.getLogger('launcher.market').info('插件安装完成：%s', plugin_id)
            self._set_progress(plugin_id, '已安装')
        except Exception as exc:  # noqa: BLE001
            logging.getLogger('launcher.market').error('插件安装失败：%s（%s）', plugin_id, exc)
            self._set_progress(plugin_id, f'失败：{exc}')
        finally:
            self.changed.emit()

    def _download(self, urls: list[str]) -> bytes:
        errors = []
        for url in urls:
            try:
                return _get(url)
            except (urllib.error.URLError, OSError) as exc:
                errors.append(f'{url.split("/")[-1]}: {exc}')
        raise ValueError('所有下载源都失败（' + '；'.join(errors[:2]) + '）')

    def _extract(self, plugin_id: str, data: bytes) -> None:
        target = self._plugins_dir / plugin_id
        with tempfile.TemporaryDirectory(prefix='ca-market-') as tmp:
            root = Path(tmp)
            with zipfile.ZipFile(io.BytesIO(data)) as zf:
                for info in zf.infolist():
                    name = info.filename
                    if name.startswith('/') or '..' in Path(name).parts:
                        raise ValueError(f'压缩包里有非法路径：{name}')
                zf.extractall(root)

            # 包里必须是一个以插件 id 命名的顶层目录
            tops = [p for p in root.iterdir() if p.is_dir()]
            if len(tops) != 1 or tops[0].name != plugin_id:
                raise ValueError(f'压缩包顶层目录必须只有一个且名为 {plugin_id}')
            staged = tops[0]

            # 更新时保留本地运行时文件（config.json、log/ 之类不在包里的东西）
            keep: list[Path] = []
            if target.is_dir():
                fresh = {p.relative_to(staged) for p in staged.rglob('*')}
                for item in target.rglob('*'):
                    rel = item.relative_to(target)
                    if rel in fresh:
                        continue
                    if item.name == '__pycache__':
                        continue
                    keep.append(rel)
                backup = Path(tmp) / 'backup'
                shutil.copytree(target, backup, ignore=shutil.ignore_patterns('__pycache__'))
                shutil.rmtree(target, ignore_errors=True)
                shutil.copytree(staged, target)
                for rel in keep:
                    src = backup / rel
                    dst = target / rel
                    if src.is_dir() or not src.exists() or dst.exists():
                        continue
                    dst.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(src, dst)
            else:
                shutil.copytree(staged, target)

    def _set_progress(self, plugin_id: str, text: str) -> None:
        with self._lock:
            self._installing[plugin_id] = text
        self.changed.emit()
