"""自启动插件列表的存储。

结构（`launcher/config/autostart.json`）：

    {
      "enabled": true,                 # 自启动总开关
      "activeList": "default",         # 当前生效的列表 id
      "lists": [
        { "id": "default", "name": "默认", "plugins": ["countdown"] }
      ]
    }

一个插件可以属于多张列表；列表可以有任意多张。
"""
from __future__ import annotations

import json
import re
import uuid
from pathlib import Path

from PySide6.QtCore import QObject, Signal, Slot

DEFAULT_LIST_ID = "default"
DEFAULT_LIST_NAME = "默认"


class AutostartStore(QObject):
    """读写自启动列表，并把整份状态以 JSON 暴露给 QML。"""

    changed = Signal()

    def __init__(self, path: Path, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._path = Path(path)
        self._state = self._load()

    # ── 读写文件 ──────────────────────────────────────────
    def _blank(self) -> dict:
        return {
            "enabled": True,
            "activeList": DEFAULT_LIST_ID,
            "lists": [{"id": DEFAULT_LIST_ID, "name": DEFAULT_LIST_NAME, "plugins": []}],
        }

    def _load(self) -> dict:
        try:
            raw = json.loads(self._path.read_text(encoding="utf-8-sig"))
        except (OSError, json.JSONDecodeError):
            return self._blank()
        return self._normalize(raw)

    def _normalize(self, raw) -> dict:
        state = self._blank()
        if not isinstance(raw, dict):
            return state

        state["enabled"] = bool(raw.get("enabled", True))

        lists_raw = raw.get("lists")
        lists = []
        if isinstance(lists_raw, list):
            for item in lists_raw:
                if not isinstance(item, dict):
                    continue
                lid = str(item.get("id") or "").strip() or uuid.uuid4().hex[:8]
                name = str(item.get("name") or "").strip() or "未命名"
                plugins = item.get("plugins")
                ids = []
                if isinstance(plugins, list):
                    for pid in plugins:
                        pid = str(pid).strip()
                        if pid and pid not in ids:
                            ids.append(pid)
                lists.append({"id": lid, "name": name, "plugins": ids})
        if not lists:
            lists = [{"id": DEFAULT_LIST_ID, "name": DEFAULT_LIST_NAME, "plugins": []}]
        state["lists"] = lists

        active = str(raw.get("activeList") or "")
        if not any(x["id"] == active for x in lists):
            active = lists[0]["id"]
        state["activeList"] = active
        return state

    def _save(self) -> None:
        try:
            self._path.parent.mkdir(parents=True, exist_ok=True)
            tmp = self._path.with_suffix(".json.tmp")
            tmp.write_text(json.dumps(self._state, ensure_ascii=False, indent=2) + "\n",
                           encoding="utf-8")
            tmp.replace(self._path)
        except OSError:
            pass
        self.changed.emit()

    # ── 查询 ──────────────────────────────────────────────
    def _find(self, list_id: str) -> dict | None:
        for item in self._state["lists"]:
            if item["id"] == list_id:
                return item
        return None

    @Slot(result=str)
    def stateJson(self) -> str:
        # 顺带清掉已经卸载的插件
        self._prune_missing()
        return json.dumps(self._state, ensure_ascii=False)

    def _prune_missing(self) -> None:
        """插件被卸载后，自动从列表里移除（不写盘，避免频繁 IO）。"""
        try:
            plugins_dir = Path(__file__).resolve().parent / "plugins"
            if not plugins_dir.is_dir():
                return
            existing = {p.name for p in plugins_dir.iterdir() if p.is_dir()}
        except OSError:
            return
        changed = False
        for item in self._state["lists"]:
            kept = [pid for pid in item["plugins"] if pid in existing]
            if len(kept) != len(item["plugins"]):
                item["plugins"] = kept
                changed = True
        if changed:
            self._save()

    # ── 修改 ──────────────────────────────────────────────
    @Slot(str, str, result=bool)
    def addPlugin(self, list_id: str, plugin_id: str) -> bool:
        target = self._find(list_id)
        if target is None or not plugin_id:
            return False
        if plugin_id in target["plugins"]:
            return True
        target["plugins"].append(plugin_id)
        self._save()
        return True

    @Slot(str, str, result=bool)
    def removePlugin(self, list_id: str, plugin_id: str) -> bool:
        target = self._find(list_id)
        if target is None:
            return False
        if plugin_id not in target["plugins"]:
            return False
        target["plugins"].remove(plugin_id)
        self._save()
        return True

    @Slot(str, result=str)
    def createList(self, name: str) -> str:
        lid = "l" + uuid.uuid4().hex[:8]
        clean = re.sub(r"\s+", " ", str(name or "")).strip()[:16] or "新列表"
        self._state["lists"].append({"id": lid, "name": clean, "plugins": []})
        self._state["activeList"] = lid
        self._save()
        return lid

    @Slot(str, result=bool)
    def deleteList(self, list_id: str) -> bool:
        if len(self._state["lists"]) <= 1:
            return False                      # 至少保留一张
        before = len(self._state["lists"])
        self._state["lists"] = [x for x in self._state["lists"] if x["id"] != list_id]
        if len(self._state["lists"]) == before:
            return False
        if self._state["activeList"] == list_id:
            self._state["activeList"] = self._state["lists"][0]["id"]
        self._save()
        return True

    @Slot(str, str, result=bool)
    def renameList(self, list_id: str, name: str) -> bool:
        target = self._find(list_id)
        if target is None:
            return False
        clean = re.sub(r"\s+", " ", str(name or "")).strip()[:16]
        if not clean:
            return False
        target["name"] = clean
        self._save()
        return True

    @Slot(str, result=bool)
    def setActiveList(self, list_id: str) -> bool:
        if self._find(list_id) is None:
            return False
        self._state["activeList"] = list_id
        self._save()
        return True

    @Slot(bool, result=bool)
    def setEnabled(self, enabled: bool) -> bool:
        self._state["enabled"] = bool(enabled)
        self._save()
        return True

    # ── 供首页使用：当前生效列表 ───────────────────────────
    @Slot(result=str)
    def activeJson(self) -> str:
        """返回 {enabled, list:{id,name,plugins}}，给首页面板用。"""
        self._prune_missing()
        active = self._find(self._state["activeList"])
        if active is None:
            active = self._state["lists"][0]
        return json.dumps({
            "enabled": self._state["enabled"],
            "list": active,
        }, ensure_ascii=False)
