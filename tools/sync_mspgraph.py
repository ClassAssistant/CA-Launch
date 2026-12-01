#!/usr/bin/env python3
"""把上游 msp-graph 的 HTML 实现同步到启动器里。

上游仓库：https://github.com/WenJin6470/MSP-NodeNetworkVisualization
只取 `HTML/` 目录下的运行必需文件（server.py / mspgraph / web / config /
topology.json / README.md），docs、tests、deploy 和 __pycache__ 都不带。

用法::

    python tools/sync_mspgraph.py --check     # 只看有没有新提交
    python tools/sync_mspgraph.py             # 有更新就拉下来覆盖 tools/mspgraph
    python tools/sync_mspgraph.py --force     # 不管有没有更新都重新同步
    python tools/sync_mspgraph.py --from-local D:\\...\\msp-graph
                                              # 网络不通时，从本地克隆同步

同步后会把提交号写进 `tools/mspgraph/VENDORED.json`，下次比对用。
"""
from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime
from pathlib import Path

UPSTREAM = "https://github.com/WenJin6470/MSP-NodeNetworkVisualization.git"
SUBDIR = "HTML"
TARGET = Path(__file__).resolve().parent / "mspgraph"
STAMP = TARGET / "VENDORED.json"

#: 从上游 HTML/ 里拷哪些东西过来
WANTED = [
    ("server.py", False),
    ("topology.json", False),
    ("README.md", False),
    ("mspgraph", True),
    ("web", True),
    ("config", True),
]

SKIP_DIRS = {"__pycache__", ".pytest_cache", "node_modules"}


def run_git(args: list[str], cwd: Path | None = None) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["git", *args],
        cwd=str(cwd) if cwd else None,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=180,
    )


def remote_head(url: str) -> str | None:
    try:
        proc = run_git(["ls-remote", url, "HEAD"])
    except (OSError, subprocess.SubprocessError) as exc:
        print(f"  ！git 调用失败：{exc}")
        return None
    if proc.returncode != 0:
        print(f"  ！连不上上游：{proc.stderr.strip()[:200]}")
        return None
    line = (proc.stdout or "").strip().splitlines()
    return line[0].split()[0] if line else None


def read_stamp() -> dict:
    try:
        return json.loads(STAMP.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}


def copy_tree(src_root: Path, verbose: bool = True) -> int:
    """把 src_root（= 上游的 HTML 目录）里的必需文件拷到 TARGET。"""
    if not src_root.is_dir():
        raise SystemExit(f"源目录不存在：{src_root}")

    TARGET.mkdir(parents=True, exist_ok=True)
    count = 0
    for name, is_dir in WANTED:
        src = src_root / name
        if not src.exists():
            print(f"  · 跳过（上游没有）：{name}")
            continue
        dst = TARGET / name
        if is_dir:
            if dst.exists():
                shutil.rmtree(dst)
            shutil.copytree(
                src, dst,
                ignore=shutil.ignore_patterns(*SKIP_DIRS, "*.pyc"),
            )
            count += sum(1 for _ in dst.rglob("*") if _.is_file())
        else:
            shutil.copy2(src, dst)
            count += 1
        if verbose:
            print(f"  ✓ {name}")
    return count


def main(argv: list[str] | None = None) -> int:
    # 控制台可能是 GBK，先把输出改成 UTF-8，避免 ✓ / · 这类符号直接抛异常
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")
        except (AttributeError, ValueError):
            pass

    parser = argparse.ArgumentParser(description="同步上游 msp-graph 的 HTML 实现")
    parser.add_argument("--check", action="store_true", help="只检查有没有新提交")
    parser.add_argument("--force", action="store_true", help="没有更新也重新同步")
    parser.add_argument("--from-local", metavar="PATH",
                        help="从本地克隆同步（网络不通时用），路径指向 msp-graph 仓库根")
    args = parser.parse_args(argv)

    stamp = read_stamp()
    current = stamp.get("commit", "")
    print(f"本地副本：{current[:12] or '（没有记录）'}  {TARGET}")

    # ── 来源 1：本地克隆 ────────────────────────────────────
    if args.from_local:
        src = Path(args.from_local).resolve()
        if not (src / SUBDIR).is_dir():
            print(f"  ！{src} 下没有 {SUBDIR}/")
            return 2
        proc = run_git(["rev-parse", "HEAD"], cwd=src)
        commit = (proc.stdout or "").strip() if proc.returncode == 0 else ""
        print(f"本地克隆 HEAD：{commit[:12]}")
        if commit == current and not args.force:
            print("已经是最新，不用同步。")
            return 0
        if args.check:
            print("有差异（--check 不写入）。")
            return 0
        n = copy_tree(src / SUBDIR)
        write_stamp(commit, source="local")
        print(f"同步完成：{n} 个文件")
        return 0

    # ── 来源 2：上游 ───────────────────────────────────────
    head = remote_head(UPSTREAM)
    if head is None:
        print("连不上上游；可以改用 --from-local 指向本地克隆。")
        return 2
    print(f"上游 HEAD：{head[:12]}")

    if head == current and not args.force:
        print("已经是最新，不用同步。")
        return 0
    if args.check:
        print("上游有新提交（--check 不写入）。")
        return 0

    with tempfile.TemporaryDirectory(prefix="mspgraph-") as tmp:
        tmp_dir = Path(tmp)
        print("克隆上游（--depth 1）…")
        proc = run_git(["clone", "--depth", "1", UPSTREAM, str(tmp_dir / "repo")])
        if proc.returncode != 0:
            print(f"  ！克隆失败：{proc.stderr.strip()[:300]}")
            return 2
        n = copy_tree(tmp_dir / "repo" / SUBDIR)

    write_stamp(head, source="upstream")
    print(f"同步完成：{n} 个文件")
    return 0


def write_stamp(commit: str, source: str) -> None:
    payload = {
        "upstream": UPSTREAM,
        "subdir": SUBDIR,
        "commit": commit,
        "source": source,
        "synced_at": datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
        "note": "由 tools/sync_mspgraph.py 生成；改上游代码请先同步，别直接改这里的文件。",
    }
    STAMP.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
                     encoding="utf-8")


if __name__ == "__main__":
    raise SystemExit(main())
