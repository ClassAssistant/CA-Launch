"""MSP 节点能力清单：给「MSP 管理 → 节点详情」提供工具与信号的详细说明。

数据来源：
  · 插件目录下 `Config/msp/catalog.json`（电子课表这类自带清单的插件）；
  · `Config/event_rules.json`（事件系统里的规则 → schedule.event.* 信号）；
  · 内置描述表（例如自动关机的 shutdown 工具）；
  · 兜底：`plugin.json` 里 `msp.tools` 只给名字时，按名字显示。

输出结构（供 QML 注入节点详情页）：

    {
      "schedule4": {
        "label": "电子课表",
        "description": "...",
        "tools": [
          {"name": "...", "summary": "...", "inputs": [...], "outputs": [...]},
        ],
        "signals": [
          {"name": "schedule.class.start", "summary": "...",
           "trigger": "每次上课时", "payload": [...]},
        ],
      }
    }
"""
from __future__ import annotations

import json
from pathlib import Path
from typing import Any, Dict, List, Optional

#: 没有清单文件时，按工具名补一份说明（目前只有自动关机）
BUILTIN_TOOLS: Dict[str, Dict[str, Any]] = {
    "shutdown": {
        "name": "shutdown",
        "summary": "弹出关机提醒窗口，倒计时结束后关机（期间可在窗口里取消）",
        "inputs": [
            {"name": "reason", "type": "string", "required": False,
             "desc": "关机原因，会显示在提醒窗口里"},
            {"name": "seconds", "type": "int", "required": False,
             "desc": "提醒窗口的倒计时秒数，0 表示用插件设置（范围 5~300）"},
        ],
        "outputs": [
            {"name": "status", "type": "string", "desc": "ok / err"},
            {"name": "countdown", "type": "int", "desc": "实际倒计时秒数"},
            {"name": "message", "type": "string", "desc": "给调用方的结果说明"},
        ],
    },
}

TRIGGER_LABELS: Dict[str, str] = {
    'class_start': '每次上课时',
    'class_end': '每次下课时',
    'lesson_start': '指定课时开始时',
    'lesson_end': '指定课时结束时',
    'lesson_before': '某节课开始前 N 分钟',
    'day_start': '每天首次运行后',
}


def _load_json(path: Path) -> Any:
    try:
        return json.loads(path.read_text(encoding="utf-8-sig"))
    except (OSError, ValueError):
        return None


def _fields(raw: Any) -> List[Dict[str, Any]]:
    out: List[Dict[str, Any]] = []
    for item in raw if isinstance(raw, list) else []:
        if not isinstance(item, dict):
            continue
        name = str(item.get("name") or "").strip()
        if not name:
            continue
        out.append({
            "name": name,
            "type": str(item.get("type") or "string"),
            "required": bool(item.get("required")),
            "desc": str(item.get("desc") or ""),
        })
    return out


def _trigger_text(trigger: Dict[str, Any]) -> str:
    ttype = str(trigger.get("type") or "")
    if ttype == "at_time":
        return f'每天 {trigger.get("time") or "—"}'
    if ttype == "lesson_before":
        period = trigger.get("period") or 0
        where = f"第 {period} 节" if period else "每节课"
        return f'{where}开始前 {trigger.get("minutes") or 5} 分钟'
    return TRIGGER_LABELS.get(ttype, ttype or "—")


def _short_time(rule: Dict[str, Any]) -> str:
    """把事件规则的时间说人话。"""
    rtype = str(rule.get("type") or "date")
    clock = str(rule.get("time") or "—")
    if rtype == "daily":
        return f"每天 {clock}"
    if rtype in ("weekly", "odd_week", "even_week"):
        weekday = int(rule.get("weekday") or 0)
        names = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
        prefix = {"weekly": "每周", "odd_week": "单周", "even_week": "双周"}[rtype]
        return f"{prefix}{names[weekday].replace('周', '')} {clock}"
    if rtype == "monthly":
        return f"每月 {rule.get('day')} 日 {clock}"
    if rtype == "yearly":
        return f"每年 {rule.get('month')} 月 {rule.get('day')} 日 {clock}"
    return f"{rule.get('date') or '—'} {clock}"


def build_node_api(plugins_dir: Path) -> Dict[str, Dict[str, Any]]:
    """扫描插件目录，生成 {node_id: 能力说明}。"""
    result: Dict[str, Dict[str, Any]] = {}
    if not plugins_dir.is_dir():
        return result

    for child in sorted(plugins_dir.iterdir(), key=lambda p: p.name.lower()):
        manifest_path = child / "plugin.json"
        manifest = _load_json(manifest_path)
        if not isinstance(manifest, dict):
            continue
        msp = manifest.get("msp") or {}
        node_id = str(msp.get("node") or "").strip()
        if not node_id:
            continue

        entry: Dict[str, Any] = {
            "label": str(manifest.get("name") or node_id),
            "description": str(manifest.get("description") or ""),
            "tools": [],
            "signals": [],
        }

        # 1) 自带清单：先看启动器里的 .msp/<id>/catalog.json（插件在启动器里时数据放这），
        #    再看插件目录（独立运行 / 旧版本）
        candidates = [
            plugins_dir.parent / '.msp' / child.name / 'catalog.json',
            child / '.msp' / 'catalog.json',
            child / 'Config' / 'msp' / 'catalog.json',
        ]
        catalog = None
        for candidate in candidates:
            catalog = _load_json(candidate)
            if isinstance(catalog, dict):
                break
        if isinstance(catalog, dict):
            for tool in catalog.get("tools") or []:
                if not isinstance(tool, dict) or not tool.get("enabled", True):
                    continue
                name = str(tool.get("name") or "")
                if not name:
                    continue
                entry["tools"].append({
                    "name": name,
                    "summary": str(tool.get("desc") or ""),
                    "builtin": tool.get("kind") == "builtin",
                    "inputs": _fields(tool.get("inputs")),
                    "outputs": _fields(tool.get("output")),
                })
            for signal in catalog.get("signals") or []:
                if not isinstance(signal, dict) or not signal.get("enabled", True):
                    continue
                name = str(signal.get("name") or "")
                if not name:
                    continue
                entry["signals"].append({
                    "name": name,
                    "summary": str(signal.get("desc") or ""),
                    "trigger": _trigger_text(signal.get("trigger") or {}),
                    "payload": _fields(signal.get("payload")),
                })

        # 2) 事件系统规则 → schedule.event.* 信号
        rules = _load_json(child / "Config" / "event_rules.json")
        if isinstance(rules, list):
            for rule in rules:
                if not isinstance(rule, dict):
                    continue
                var = str(rule.get("signal_var") or rule.get("name") or "").strip()
                if not var:
                    continue
                entry["signals"].append({
                    "name": f"schedule.event.{var}",
                    "summary": str(rule.get("desc") or rule.get("name") or "事件信号"),
                    "trigger": _short_time(rule),
                    "payload": [
                        {"name": "event", "type": "string", "required": False,
                         "desc": "事件变量名"},
                        {"name": "name", "type": "string", "required": False,
                         "desc": "事件名称"},
                        {"name": "triggerTime", "type": "time", "required": False,
                         "desc": "触发时间（HH:MM）"},
                    ],
                })

        # 3) 兜底：清单里只写了名字
        for tool_name in msp.get("tools") or []:
            name = str(tool_name or "").strip()
            if not name or any(t["name"] == name for t in entry["tools"]):
                continue
            known = BUILTIN_TOOLS.get(name)
            if known:
                entry["tools"].append(dict(known))
            else:
                entry["tools"].append({
                    "name": name,
                    "summary": str(manifest.get("description") or ""),
                    "inputs": [],
                    "outputs": [],
                })

        # 节点没有任何工具和信号就不展示
        if entry["tools"] or entry["signals"]:
            result[node_id] = entry

    return result


def to_json(plugins_dir: Path) -> str:
    """给 QML 注入用的 JSON 文本。"""
    return json.dumps(build_node_api(plugins_dir), ensure_ascii=False)
