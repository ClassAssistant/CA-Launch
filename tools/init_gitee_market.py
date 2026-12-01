# -*- coding: utf-8 -*-
"""初始化 ca-plugin-market 仓库并上传两个插件的发行版附件。

只做 Gitee 侧：README / marketplace.json / release / 附件。
令牌从 ~/.secrets/gitee-ca-market.txt 读取，不打印。
"""
import base64
import json
import os
import sys
import urllib.request
import urllib.error
import uuid
from pathlib import Path

OWNER = "class-assistant-update"
REPO = "ca-plugin-market"
API = "https://gitee.com/api/v5"
TOKEN_PATH = Path(os.environ["USERPROFILE"]) / ".secrets" / "gitee-ca-market.txt"
TOKEN = TOKEN_PATH.read_text(encoding="utf-8-sig").strip()

PACK_DIR = Path(os.environ["TEMP"]) / "ca-pack"
PLUGINS = [
    ("countdown", "1.1.0", "倒计时", "考试、节日、任意日期倒计时", ["课堂", "倒计时"]),
    ("autoshutdown", "1.0.0", "自动关机", "到点弹窗提醒，倒计时结束自动关机", ["课堂", "系统"]),
]


def call(method: str, path: str, data=None, raw_body=None, ctype=None):
    url = f"{API}{path}"
    body = None
    headers = {"User-Agent": "ca-market-init"}
    if raw_body is not None:
        body = raw_body
        headers["Content-Type"] = ctype
    elif data is not None:
        body = json.dumps(data).encode("utf-8")
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=body, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            text = resp.read().decode("utf-8", "replace")
            return resp.status, (json.loads(text) if text.strip().startswith(("{", "[")) else text)
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read().decode("utf-8", "replace")[:300]


def put_file(path: str, content: str, message: str):
    payload = {
        "access_token": TOKEN,
        "content": base64.b64encode(content.encode("utf-8")).decode(),
        "message": message,
    }
    status, body = call("POST", f"/repos/{OWNER}/{REPO}/contents/{path}", data=payload)
    if status in (200, 201):
        return True, "创建"
    # 已存在 → 取 sha 再更新
    st2, info = call("GET", f"/repos/{OWNER}/{REPO}/contents/{path}?access_token={TOKEN}")
    if st2 == 200 and isinstance(info, dict) and info.get("sha"):
        payload["sha"] = info["sha"]
        status, body = call("PUT", f"/repos/{OWNER}/{REPO}/contents/{path}", data=payload)
        return status in (200, 201), "更新"
    return False, f"{status} {body}"


def create_release(tag: str, name: str, body_text: str):
    payload = {"access_token": TOKEN, "tag_name": tag, "name": name,
               "body": body_text, "target_commitish": "master"}
    status, body = call("POST", f"/repos/{OWNER}/{REPO}/releases", data=payload)
    if status in (200, 201):
        return body["id"]
    st2, lst = call("GET", f"/repos/{OWNER}/{REPO}/releases?access_token={TOKEN}&per_page=100")
    if st2 == 200 and isinstance(lst, list):
        for rel in lst:
            if rel.get("tag_name") == tag:
                return rel["id"]
    raise RuntimeError(f"建 release 失败 {tag}: {status} {body}")


def upload_attachment(release_id: int, file_path: Path):
    boundary = "----ca" + uuid.uuid4().hex
    parts = []
    parts.append(f"--{boundary}\r\nContent-Disposition: form-data; name=\"access_token\"\r\n\r\n{TOKEN}\r\n".encode())
    parts.append(
        (f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"{file_path.name}\"\r\n"
         f"Content-Type: application/zip\r\n\r\n").encode()
    )
    parts.append(file_path.read_bytes())
    parts.append(f"\r\n--{boundary}--\r\n".encode())
    payload = b"".join(parts)
    status, body = call("POST", f"/repos/{OWNER}/{REPO}/releases/{release_id}/attach_files",
                        raw_body=payload, ctype=f"multipart/form-data; boundary={boundary}")
    if status in (200, 201) and isinstance(body, dict):
        return body.get("browser_download_url") or body.get("download_url") or ""
    raise RuntimeError(f"上传附件失败: {status} {body}")


def main():
    print("1) 初始化仓库文件")
    readme = (
        "# ca-plugin-market\n\n"
        "课堂助手启动器的插件市场：索引与插件包发行版附件。\n\n"
        "- `marketplace.json`：插件索引（启动器读取）\n"
        "- Releases：每个插件版本的 zip 附件（国内镜像源）\n\n"
        "主源为 Cloudflare R2（`dl.raspiserve.top`），这里是国内备用源。\n"
    )
    ok, how = put_file("README.md", readme, "docs: 初始化插件市场仓库")
    print(f"   README.md {how} ok={ok}")

    index = {"schema": 1, "updated": "", "plugins": []}
    ok2, how2 = put_file("marketplace.json", json.dumps(index, ensure_ascii=False, indent=2),
                         "chore: 初始化索引")
    print(f"   marketplace.json {how2} ok={ok2}")

    print("2) 上传发行版附件")
    entries = []
    for pid, ver, name, summary, tags in PLUGINS:
        zip_path = PACK_DIR / f"{pid}-{ver}.zip"
        if not zip_path.exists():
            print(f"   !! 找不到 {zip_path}")
            continue
        tag = f"{pid}-v{ver}"
        rid = create_release(tag, f"{name} {ver}", f"{name} {ver} 发行版")
        url = upload_attachment(rid, zip_path)
        size = zip_path.stat().st_size
        import hashlib
        sha = hashlib.sha256(zip_path.read_bytes()).hexdigest()
        print(f"   {tag}: release={rid} size={size} url={'ok' if url else '空'}")
        entries.append({
            "id": pid, "name": name, "version": ver, "summary": summary,
            "author": "课堂助手", "tags": tags, "settings": {"type": "html"},
            "size": size, "sha256": sha,
            "package": {"url": url, "provider": "gitee"},
            "mirrors": [],
            "published": "2026-11-30",
        })

    print("3) 写入索引")
    from datetime import datetime, timezone
    doc = {"schema": 1, "updated": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
           "plugins": entries}
    ok3, how3 = put_file("marketplace.json", json.dumps(doc, ensure_ascii=False, indent=2),
                         "feat: 收录 countdown 与 autoshutdown")
    print(f"   marketplace.json {how3} ok={ok3}")

    print("\n4) 结果")
    for e in entries:
        print(f"   {e['id']} {e['version']}  {e['size']} B  {e['package']['url']}")


if __name__ == "__main__":
    main()
