# 课堂助手启动器 · 交接文档

> 写给接手这个项目的开发者。
> 目标：看完这一份，能跑起来、能改、能接着做「班级设置」和「自动化编辑」两个功能。
> 写于 2026-12-03，对应版本 `v1.0.0`（提交 `a3b586a` 之后）。

---

## 0. 速览

| 问题 | 答案 |
|---|---|
| 这是什么 | Windows 桌面启动器，用 PySide6 + QML 写的，界面照着 PCL2 做 |
| 它管什么 | 插件（启动/停止/设置）、插件市场、MSP 节点可视化、日志 |
| 代码在哪 | `D:\DELL\Code\课堂助手\launcher`（仓库 `ClassAssistant/CA-Launch`） |
| 配套设施 | 课表插件 `ClassAssistant/Schedule4.0`；市场服务端 `market-worker/`（Cloudflare Worker + R2） |
| 现在缺什么 | ① 首页「班级设置」没做；② 自动化编辑是静态占位 |
| 先做什么 | 先把 MSP 那一章（第 7 章）读透——自动化编辑完全建立在它上面 |

---

## 1. 技术栈与运行环境

| 项 | 版本 / 说明 |
|---|---|
| Python | 3.14（必须用 `launcher/.venv/Scripts/python.exe`） |
| PySide6 | 6.12 / Qt 6.12，QML 模块 `Launcher 1.0` |
| WebEngine | 用于嵌入 msp-graph 页面与插件的 HTML 设置页 |
| 目标系统 | Windows 10/11，教室一体机（触摸屏），窗口最小 900×600 |

**依赖安装**（如果重建 venv）：

```powershell
cd D:\DELL\Code\课堂助手\launcher
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
```

**启动**：

```powershell
.\run.ps1              # 或 .\run.bat，日志同时写 log/ 与终端
.\.venv\Scripts\python.exe main.py --page 2   # 直接打开自动化页
```

**自测截图**（改完 QML 一定要跑）：

```powershell
.\.venv\Scripts\python.exe main.py --page 0 --screenshot _chk.png --screenshot-delay 1500
```

没有 `file://... TypeError` 才说明 QML 没报错。

---

## 2. 代码结构

### 2.1 Python 模块

| 文件 | 职责 | 关键点 |
|---|---|---|
| `main.py` | 程序入口：日志、QApplication、QML 引擎、上下文属性、生命周期 | `Runtime` / `WindowController` 定义在这里 |
| `plugin_store.py` | 插件扫描、启动、停止、设置页 HTTP 服务 | `listJson` / `runPlugin` / `stopPlugin` / `openNativeSettings` / `settingsUrl` |
| `market.py` | 插件市场客户端：拉索引、下载、校验、解压安装 | 后台线程，UI 轮询 `stateJson` |
| `msp_graph_host.py` | 托管 msp-graph agent，生成配置与 overlay，暴露 `nodeApiJson` | 随启动器起停，端口随机 |
| `msp_paths.py` | MSP 节点注册目录的**唯一**约定：`<启动器>/.msp/nodes` | 插件也 import 它 |
| `node_api.py` | 汇总每个 MSP 节点的工具/信号说明 | 供节点详情页注入 |
| `autostart_store.py` | 自启动清单（`config/autostart.json`） | 首页「一键启动」用它 |
| `launcher_settings.py` | 启动器设置：开机自启（HKCU Run）、启动进托盘 | QML 的 `AppSettings` |
| `logging_setup.py` | 日志：按天文件 + 彩色控制台 + Qt/线程异常捕获 | `setup_logging()` 幂等 |

### 2.2 QML 结构

```
qml/Launcher/
├─ Main.qml            主窗口：标题栏 + 页面栈 + 无边框/阴影/圆角遮罩
├─ TopBar.qml          顶部标签（首页/插件/自动化/关于）+ 窗口按钮 + 拖动
├─ HomePage.qml        首页：班级面板、一键启动、自启动清单、加载状态
├─ PluginPage.qml      插件管理 / 插件市场 / 插件设置（WebEngine）
├─ AutomationPage.qml  自动化页：MSP 管理（嵌 msp-graph）、自动化编辑（占位）
├─ AboutPage.qml       关于 / 开源许可 / 启动器的设置
├─ AutostartPage.qml   自启动清单编辑页
├─ Theme.qml           单例：颜色、圆角、字号、动画时长
└─ *.qml 组件          PCard / PButton / PDialog / Reveal / Switch / SideBar /
                       SideItem / TabButton / Icon / WindowButton
```

### 2.3 Python ↔ QML 桥接（**最容易踩坑的地方**）

`main.py` 注册了 7 个上下文属性：

| 属性 | 类型 | 用途 |
|---|---|---|
| `Win` | `WindowController` | `minimize` / `toggleMaximize` / `close` / `startDrag` / `startResize(edge)` |
| `Runtime` | `Runtime` | `page` / `allowAutostart` / `startHidden` / `version` / `appDir` / `logDir` / `qtVersion` / `pythonVersion` |
| `Plugins` | `PluginStore` | 插件列表与启停 |
| `Autostart` | `AutostartStore` | 自启动清单 |
| `AppSettings` | `LauncherSettings` | 启动器设置 |
| `MspGraph` | `MspGraphHost` | `url` / `ready` / `status` / `nodeApiJson` |
| `Market` | `Market` | `stateJson` / `refresh()` / `install(id)` |

> ⚠️ **坑**：在**模块（Module）里的组件**中，直接在绑定里读 `AppSettings` / `MspGraph` 这类上下文属性会拿到 `null`
> （绑定在模块初始化时就被解析了）。现有代码的统一做法是：
>
> 1. 页面里写本地 `property`（如 `property bool mspReady: false`）；
> 2. 用 `Timer` 每 500ms 调用一个函数，在**函数体里**读上下文属性，再写回本地属性；
> 3. 界面只绑本地属性。
>
> 见 `AutomationPage.qml` 的 `syncMsp()`、`AboutPage.qml` 的 `syncRuntime()`。

---

## 3. 启动流程与生命周期

```
main()
 ├─ 解析参数（--page / --screenshot / --offscreen / --screenshot-delay）
 ├─ setup_logging(log/)                      # 日志先起，后面每一步都有记录
 ├─ QtWebEngineQuick.initialize()            # 必须在 QGuiApplication 之前
 ├─ QGuiApplication / QQmlApplicationEngine
 ├─ 上下文属性注册（见 2.3）
 ├─ load Main.qml；attach 窗口
 ├─ MspGraphHost.start()（非截图模式）        # 起 msp-graph agent
 ├─ 自启动插件（allowAutostart 且清单非空）
 ├─ 决定是否进托盘（start_hidden）
 └─ app.exec()
      └─ aboutToQuit: msp_graph.stop() / plugins.stopAll()
```

**退出清理**：`wire_plugin_cleanup()` 在 `aboutToQuit` 里停所有插件（进程树 `taskkill /T /F`）与 msp-graph。

---

## 4. 插件系统

### 4.1 清单 `plugins/<id>/plugin.json`

```jsonc
{
  "id": "countdown",
  "name": "倒计时",
  "version": "1.1.1",
  "author": "课堂助手",
  "description": "……",
  "icon": "icon.svg",
  "runtime": "python",
  "entry": "countdown.py",
  "settings": {
    "type": "html",              // html | native
    "entry": "settings/index.html",
    "title": "倒计时"
  },
  "parentPid": true,             // 默认 true：启动器把 --parent-pid 传进去
  "msp": { "node": "countdown", "tools": ["…"] },
  "tags": ["课堂"]
}
```

| 字段 | 说明 |
|---|---|
| `entry` | Python 入口；用**启动器的解释器**启动 |
| `settings.type=html` | 插件目录通过内置 HTTP 服务暴露，`settings/index.html` 用 WebEngine 打开 |
| `settings.type=native` | 插件自己开窗口；`settings.entry` + `settings.args` 指定入口与参数 |
| `parentPid=false` | 插件自管主循环（课表就是这样，用 `main.py --settings` 开设置窗） |
| `msp` | 声明 MSP 节点 id 与工具名，启动器据此生成 overlay 与能力清单 |

### 4.2 生命周期

```
runPlugin(id) → subprocess.Popen([python, entry, --parent-pid <pid>])
             → 记录 pid；插件退出后从 _procs 移除
stopPlugin(id) → taskkill /PID <pid> /T /F（venv 的 python.exe 是 stub，会再起一个子进程）
```

- **venv 坑**：`.venv\Scripts\python.exe` 会 fork 出真正的解释器，所以杀进程必须 `/T`。
- **设置页**：`openNativeSettings(id)` 单独记一份进程，已开着就不会重复开；退出时一起清理。
- **HTML 设置页**：`plugins/settingsUrl(id)` 返回 `http://127.0.0.1:<port>/<settings.entry>`。

### 4.3 插件目录约定

```
plugins/<id>/
├─ plugin.json
├─ 代码（*.py 或 exe）
├─ settings/          # HTML 设置页（可选）
├─ config.json        # 插件自己的配置（运行时生成，不入库）
└─ log/               # 插件自己的日志（不入库）
```

---

## 5. 插件市场

### 5.1 数据源

```
索引：https://dl.raspiserve.top/index/marketplace.json       （Cloudflare R2）
包  ：https://dl.raspiserve.top/packages/<id>/<ver>/<id>-<ver>.zip
镜像：Gitee release 附件（同上文件名）
```

索引条目：

```jsonc
{
  "id": "schedule", "name": "电子课表", "version": "4.1.0",
  "summary": "...", "author": "课堂助手", "tags": ["课表"],
  "settings": { "type": "native" },
  "size": 289269, "sha256": "cdcf2046…",
  "package": { "url": "https://dl.raspiserve.top/packages/schedule/4.1.0/schedule-4.1.0.zip",
               "provider": "r2" },
  "mirrors": [{ "provider": "gitee", "url": "https://gitee.com/…/schedule-4.1.0.zip" }],
  "published": "2026-12-02"
}
```

### 5.2 安装流程（`market.py`）

```
刷新索引（后台线程，UI 读 stateJson）
  ↓
install(id)：
  下载 package.url → 失败再试 mirrors
  → 校验 size + sha256
  → 校验 zip 路径（拒绝 ..，顶层目录必须等于 id）
  → 解压到 plugins/<id>/
  → 若是更新：先备份旧目录，装完后把「新包里没有、旧目录里有」的文件放回（如 config.json）
```

### 5.3 服务端 `market-worker/`

| 文件 | 说明 |
|---|---|
| `src/index.js` | Worker：`GET /`（上传页）、`GET /api/health`、`GET /api/plugin?id=`、`POST /api/upload` |
| `src/page.js` | 上传页（新插件/更新插件、自动查版本、建议下一个版本号） |
| `wrangler.toml` | R2 绑定 `PACKAGES` → 桶 `ca-market`，`GITEE_*` 变量 |

上传接口鉴权：由 `wrangler.toml` 的 `OPEN_UPLOAD` 控制。

- `OPEN_UPLOAD = "1"`（当前）→ **公开上传**，不需要登录，谁都能传；
- `OPEN_UPLOAD = "0"` → 需要 Cloudflare Access 注入的 `cf-access-jwt-assertion`，或 `DEV_TOKEN`（联调用，别留）。

> 2026-12-08 按需求临时删掉了 Access 应用、把 `OPEN_UPLOAD` 设为 1，上传页对所有人开放。
> 要恢复：在 Cloudflare Zero Trust → Access → Applications 重新建一个 `admin.raspiserve.top` 的应用，
> 再把 `OPEN_UPLOAD` 改回 `0` 并 `wrangler deploy`。

部署：

```powershell
cd market-worker
$env:NODE_OPTIONS="--dns-result-order=ipv4first --no-network-family-autoselection"
wrangler deploy
```

### 5.4 发布新版本（手工流程）

1. 改插件代码 → 升 `plugin.json` 的 `version`；
2. 打包：`zip` 顶层目录必须是插件 id，排除 `__pycache__/`、`log/`、`config.json`、`.msp/`；
3. 上传 R2：

```powershell
$env:CLOUDFLARE_API_TOKEN = Get-Content "$env:USERPROFILE\.secrets\cloudflare-api-token.txt" -Raw
$env:CLOUDFLARE_ACCOUNT_ID = "6655c3a6d86d64d521ea83b66c817cdb"
wrangler r2 object put "ca-market/packages/<id>/<ver>/<id>-<ver>.zip" --file=<zip> --remote --content-type=application/zip
wrangler r2 object put "ca-market/index/marketplace.json" --file=<index> --remote --content-type="application/json; charset=utf-8"
```

4. Gitee 镜像：建 release（tag `<id>-v<ver>`）→ 上传附件。
   **上传前先删同名附件**，否则会堆出一堆重复文件（`Delete /repos/{owner}/{repo}/releases/{id}/attach_files/{aid}`）。
5. 同步 Gitee 仓库里的 `marketplace.json`。

> 令牌：`~/.secrets/cloudflare-api-token.txt`、`~/.secrets/gitee-ca-market.txt`。
> Gitee 的 token **必须放在 JSON body**（`access_token` 字段），放 header 会 401。

---

## 6. MSP 管理（★ 自动化编辑的基础，重点读）

### 6.1 概念

MSP 是插件之间通信的协议（Python 实现：`msp-py`）。一个进程可以：

- 注册成**节点**，在目录里留一个声明文件（node_id / endpoint / 时间戳）；
- 对外**提供工具**（tool，别人调用 → 返回数据）；
- 对外**广播信号**（signal，主动推送，别人订阅）。

启动器里的角色：

| 角色 | 说明 |
|---|---|
| 节点宿主 | 启动器自己不注册节点，只说"这些插件会成为节点" |
| 可视化 | 托管 msp-graph agent，读 `.msp/nodes/*.json` 画图 |
| 能力目录 | `node_api.py` 汇总每个节点的工具/信号，注入详情页 |

### 6.2 节点注册目录与声明文件

唯一约定（`msp_paths.py`）：

```
<启动器根目录>/.msp/nodes/<node_id>.json
```

声明文件长这样（msp-py 自己写的）：

```json
{
  "node_id": "schedule4",
  "endpoint": { "transport_type": "tcp", "address": { "host": "127.0.0.1", "port": 11623 } },
  "timestamp": 1733200000.0
}
```

- **谁写**：插件里的 `MSPNode(...).start()`；
- **谁删**：`node.stop()` 会删；所以课表在退出时会把文件写回去（`teardown` 里），让它在图里显示「离线」而不是消失；
- **启动器侧**：`remove_after` 设成 7 天（`msp_graph_host.py`），过期节点才会被移除。

> 独立运行课表时，它自己的 MSP 数据放在 `<课表>/.msp/`（见课表仓库的 `msp_storage.py`）；
> 一旦在启动器里（`<启动器>/plugins/schedule` 且上层有 `msp_paths.py`），
> 节点声明 → `<启动器>/.msp/nodes`，工具/信号清单与开关 → `<启动器>/.msp/schedule/`。

### 6.3 可视化：msp-graph

`msp_graph_host.py` 做的事：

1. 随机挑一个空闲端口，起 `tools/mspgraph/server.py --role agent`；
2. 写 `config/mspgraph-agent.json`（监听地址、扫描目录、overlay 路径、`stale_after` / `remove_after` 等）；
3. 写 `config/mspgraph-overlay.json`：从各插件 `plugin.json` 的 `msp` 段生成
   `{node_id, label, role, description, tools[]}`；
4. 写 `config/mspgraph-agent.log`（agent 的日志）；
5. 轮询 `/api/health`，通了就把 `url` 通知 QML；
6. 用 Windows Job Object（`KILL_ON_JOB_CLOSE`）保证启动器被强杀时 agent 也死掉。

> ⚠️ **不要直接改 `tools/mspgraph/`**：它是上游 [MSP-NodeNetworkVisualization](https://github.com/WenJin6470/MSP-NodeNetworkVisualization)
> 的 HTML 快照（`VENDORED.json` 记录版本），一同步就会被覆盖。
> - 只是 UI 微调 → 在 `AutomationPage.qml` 的 `onLoadingChanged` 里注入 CSS/JS；
> - 功能改动 → 去上游改，再 `python tools/sync_mspgraph.py`。

### 6.4 节点能力清单 `node_api.py`

`build_node_api(plugins_dir)` 返回：

```jsonc
{
  "schedule4": {
    "label": "电子课表",
    "description": "……",
    "tools": [
      { "name": "get-today-schedule",
        "summary": "获取当天或指定星期的完整课表",
        "inputs":  [{ "name": "day", "type": "enum", "required": false, "desc": "…" }],
        "outputs": [{ "name": "status", "type": "string", "desc": "…" }] }
    ],
    "signals": [
      { "name": "schedule.class.start",
        "summary": "上课事件…",
        "trigger": "每次上课时",
        "payload": [{ "name": "event", "type": "string", … }] }
    ]
  }
}
```

数据来源（按顺序）：

1. `<启动器>/.msp/<插件id>/catalog.json`（插件在启动器里时，课表就是这个）
2. `<插件>/.msp/catalog.json`（独立运行过的插件）
3. `<插件>/Config/msp/catalog.json`（旧位置 / 自带模板）
4. 插件的事件规则 `Config/event_rules.json` → 转成 `schedule.event.<变量名>` 信号
5. `plugin.json` 里只写了工具名 → 用 `BUILTIN_TOOLS` 内置描述表（目前有 `shutdown`）

### 6.5 详情页是怎么被"增强"的

msp-graph 自己的详情面板只显示 `description` 和工具名。启动器在页面加载完成后**注入**：

```
AutomationPage.qml::onLoadingChanged
  ├─ runJavaScript("window.__CA_NODE_API = <nodeApiJson>")
  ├─ runJavaScript(nodeApiScript)        # 一段自包含脚本
  └─ 脚本用 MutationObserver 监听 #detailBody
       每当面板重绘，就在末尾追加 / 复用 .ca-node-api 区块
```

`nodeApiScript` 渲染两块：

- **对外功能（自动化里直接调用）**：每个工具一张卡，列简介、输入参数（名称/类型/必填/说明）、返回字段；
- **对外信号（节点主动广播）**：每个信号一张卡，列触发时机、载荷字段。

调试：

```powershell
# 起启动器后，页面标题会被脚本写成探测结果
.\.venv\Scripts\python.exe main.py --page 2
# 在 DevTools 里（或注入 JS）执行：
#   document.querySelectorAll('.ca-node-api .ca-card').length
```

> 判断节点详情是否注入成功：`document.querySelector('.ca-node-api')` 非 null，
> 且 `.ca-card` 数量 = 工具数 + 信号数。

### 6.6 课表节点（`schedule4`）现在提供什么

**工具（对外功能）**

| 工具 | 输入 | 返回 |
|---|---|---|
| `get-lesson-state` | 无 | `status`、`isInClass`、`isBreak`、`currentPeriod`、`currentSubject`、`currentStartTime`、`currentEndTime`、`remainingTime`、`nextPeriod`、`nextSubject`、`nextStartTime` |
| `get-today-schedule` | `day`（enum，可选，留空=今天） | `status`、`day`、`lessons[]`、`dividerIndices[]`、`totalPeriods` |
| `swap-course` | `day_name`、`lesson_key`、`old_subject`、`new_subject`（必填）、`swap_date`（可选） | `status`、`swap_date` |

**信号（对外广播）**

| 信号 | 触发 | 载荷 |
|---|---|---|
| `schedule.class.start` | 每次上课 | `event`、`period`、`subject`、`startTime`、`endTime` |
| `schedule.class.end` | 每次下课 | `event`、`nextPeriod`、`nextSubject`、`nextStartTime`、`leftTime` |
| `schedule.event.<变量名>` | 事件系统里配置的规则（每天/每周/单双周/每月/每年/指定日期） | `event`、`name`、`triggerTime` |

> 课表还支持**用户自定义工具/信号**（表达式引擎：`msp_types.py` / `msp_expr.py` / `msp_engine.py` / `msp_catalog.py` / `msp_editor.py`，
> 文档在课表仓库 `API文档/MSP-自定义工具-类型系统与引擎方案.md`）。自定义工具同样会出现在这里的能力清单里。

### 6.7 新增一个节点/工具时要做的事

1. 插件里用 `MSPNode(node_id, preset=Preset.LOCAL_TOOL, nodes_dir=msp_paths.nodes_dir())`；
2. `node.tool("name", "说明")(handler)`，`handler` 的参数写成 `Annotated[类型, "说明"]`（msp-py 自动生成 schema）；
3. 要在图里显示简介/工具名 → 插件 `plugin.json` 加 `"msp": {"node": "...", "tools": [...]}`；
4. 要在详情页显示参数/返回值 → 提供 `catalog.json`（参考课表），或在 `node_api.py` 的 `BUILTIN_TOOLS` 里补一条；
5. 重启启动器（overlay 与能力清单在启动时生成）。

### 6.8 调试手段

| 目的 | 方法 |
|---|---|
| 看图 | `自动化 → MSP 管理`；节点「离线」= 声明文件过期但还在 |
| 看服务状态 | `config/mspgraph-agent.log`；`MspGraph.status` 文案 |
| 看声明文件 | `.msp/nodes/*.json` |
| 用客户端调工具 | 见课表仓库 `msp_test_client.py`；或写 20 行 msp-py 探针 |
| 看启动器日志 | `log/launcher_YYYY-MM-DD.log`，`launcher.mspgraph` / `qt` |

探针最小示例：

```python
from msp import MSPNode, Preset
from msp_paths import nodes_dir
c = MSPNode("probe", preset=Preset.LOCAL_AI, nodes_dir=nodes_dir())
c.start(settle=True, settle_timeout=1.5)
print(c.connections())
print(c.fetch_manifest("schedule4"))
print(c.call("schedule4", "get-lesson-state", {}))
```

---

## 7. 待完成 A：首页「班级设置」

### 7.1 现状

- `HomePage.qml` 里按钮 **没有 `onClicked`**（第 436-441 行）；
- 班级名是硬编码的 `"高一（3）班"`（第 198 行附近）；
- 班级图片是 `assets/class.png` 一张静态占位（`tools/make_class_image.py` 生成，可以直接换成真实照片）；
- 没有任何班级数据文件、没有 Python 侧接口。

> 也就是说：图片和名字都有，但**没有"多个班级"的概念**，也没有设置入口。

### 7.2 需要决定的事（建议）

| 点 | 建议 |
|---|---|
| 数据模型 | `config/classes.json`：`{ "current": "c1", "classes": [{ "id": "c1", "name": "高一（3）班", "grade": "高一", "room": "三班教室", "teacher": "...", "note": "", "created": "…" }] }` |
| 图片 | `assets/class.png` 是当前占位（`tools/make_class_image.py` 生成）；实现时建议 `config/class-images/<id>.png`，没有就用首字色块（PCard 里已有类似做法） |
| 设置 UI | 沿用现有 `PDialog` + 卡片风格；左侧班级列表、右侧编辑（名称/年级/教室/图片/备注） |
| 与插件的关系 | 班级名应该能传给插件：启动插件时加 `--class-name`，或写进 `config/launcher.json` 让插件读 |
| 与课表的联动 | 课表的 `Config/subject_config.json` 里有班级/科目信息，考虑复用而不是再造一份 |

### 7.3 实现步骤 checklist

1. 新增 `class_store.py`（`QObject` + Slot/Property，模仿 `autostart_store.py` 的写法）；
2. `main.py` 注册上下文属性 `Classes`；
3. `HomePage.qml`：班级下拉绑 `Classes.listJson` / `Classes.currentId`，图片路径绑 `Classes.currentImage`；
4. 「班级设置」按钮 → 打开 `ClassDialog`（新 QML 文件，参考 `PDialog`）；
5. 保存后刷新首页 + 通知插件（若采用启动参数方案，改 `plugin_store.runPlugin`）；
6. 写 `--screenshot` 自测，登录 README 截图。

---

## 8. 待完成 B：自动化编辑（依赖 MSP）

### 8.1 现状

`AutomationPage.qml` 的第二个子页是**纯静态占位**：

- 标题「自动化编辑」+「未命名流程 · 草稿」；
- 左侧「步骤」是 5 条写死的 `Repeater` 数据（上课铃响/打开课表/推送提醒/记录日志/下课铃响）；
- 中间画布是装饰；
- 「预览」「保存」按钮没有逻辑。

### 8.2 和 MSP 的关系（为什么必须先做 MSP）

自动化的本质就是：**信号当触发器，工具当动作**。

```
[触发器] 课表广播 schedule.class.start
        ↓ 带着载荷 { subject: "数学", period: 2, … }
[动作]   调用某节点的工具，例如：
        · autoshutdown.shutdown(reason="下课", seconds=60)
        · schedule4.get-today-schedule(day="Monday")
        ↓ 数据可以互相引用（触发器载荷 → 动作参数）
[输出]   把结果记日志 / 再广播一个信号
```

所以：

- 触发器列表 = 各节点的 `signals`（`node_api.py` 已有完整数据：名称、触发时机、载荷字段）；
- 动作列表 = 各节点的 `tools`（同样已有：名称、简介、输入参数、返回字段）；
- **节点详情页里显示的那两块，就是自动化编辑页要用的数据源**，不要另起一套。

### 8.3 建议的数据模型（`config/automations.json`）

```jsonc
{
  "schema": 1,
  "flows": [
    {
      "id": "flow-1",
      "name": "上课自动开课表",
      "enabled": true,
      "trigger": {
        "node": "schedule4",
        "signal": "schedule.class.start",
        "filters": [ { "field": "subject", "op": "in", "value": ["语文", "数学"] } ]
      },
      "steps": [
        {
          "id": "s1",
          "type": "call_tool",              // call_tool | delay | log | emit
          "node": "autoshutdown",
          "tool": "shutdown",
          "args": {
            "reason": "{{ trigger.subject }} 下课",   // 模板引用触发器载荷
            "seconds": 60
          }
        },
        { "id": "s2", "type": "delay", "seconds": 5 },
        { "id": "s3", "type": "call_tool", "node": "schedule4", "tool": "get-lesson-state", "args": {} }
      ],
      "onError": "stop"                     // stop | continue
    }
  ]
}
```

变量引用建议统一用 `{{ path }}`（`trigger.subject`、`steps.s1.remainingTime`）。

### 8.4 Python 侧需要新增的模块

| 模块 | 职责 |
|---|---|
| `automation_store.py` | 读写 `config/automations.json`，增删改查，给 QML 提供 `listJson` |
| `automation_runner.py` | 运行时：订阅信号 → 过滤 → 依次执行步骤 → 调用工具（msp-py client） |
| `msp_client.py`（可选） | 把"用某个节点调工具"封装成同步调用 + 超时，避免 UI 线程卡住 |

要点：

- **执行放后台线程**，UI 只收结果（参考 `market.py` 的线程 + `stateJson` 轮询模式）；
- **信号订阅**：msp-py 的 receiver 侧用 `MSPNode(..., preset=Preset.LOCAL_AI)` 连到目标节点，或用 pub/sub 订阅；
- **超时与错误**：每次工具调用加 3~5 秒超时，失败按 `onError` 处理并写日志；
- **幂等**：同一信号重复到达时按 `flowId + 时间戳` 去重。

### 8.5 页面结构建议

```
┌ 触发条件 ────────────────┐┌ 流程画布 ──────────────────────┐┌ 属性 ─────────┐
│ 节点: [schedule4 ▼]       ││ (1) 当 schedule.class.start    ││ 选中的步骤:    │
│ 信号: [class.start ▼]     ││      subject in [语文, 数学]    ││ 节点 [ ▼ ]     │
│ 过滤: subject in [...]    ││      ↓                          ││ 工具 [ ▼ ]     │
│                           ││ (2) 调用 autoshutdown.shutdown  ││ 参数:          │
│ [＋ 添加动作]              ││      reason = "{{ trigger… }}"  ││   reason [...] │
└───────────────────────────┘│ (3) 延迟 5 秒                   ││   seconds [60] │
                             │                                 ││ [保存步骤]     │
                             └─────────────────────────────────┘└────────────────┘
```

- 数据全部来自 `MspGraph.nodeApiJson`（不要自己再解析插件目录）；
- 参数表单按工具 `inputs[].type` 渲染（string → 输入框，enum → 下拉，bool → Switch，int → 数字框）；
- 保存后写 `automations.json`，并让 `AutomationRunner` 重新加载。

### 8.6 分阶段落地

| 阶段 | 内容 | 验收 |
|---|---|---|
| P1 | 只读展示：从 `nodeApiJson` 列出可用触发器/动作 | 页面能看到课表的 4 个信号、3 个工具 |
| P2 | 存流程：新建/编辑/保存 `automations.json`（不执行） | 重启后流程还在 |
| P3 | 执行：订阅信号 → 调工具（先支持 `call_tool`） | 收到 `class.start` 能真的调用一次 `get-lesson-state` |
| P4 | 参数映射、过滤、delay、日志、错误处理 | 完整示例流程可跑 |

---

## 9. 日志与排查

| 现象 | 先看 |
|---|---|
| 插件起不来 | `log/launcher_*.log` 的 `launcher.plugins`；插件自己的 `plugins/<id>/log/` |
| 市场装不上 | `launcher.market`（拉索引失败/校验失败/sha 不匹配） |
| 节点图空白 | `MspGraph.status` 文案；`config/mspgraph-agent.log`；`.msp/nodes/` 是否有 json |
| QML 报错 | `qt` logger（`qInstallMessageHandler` 接管），格式 `message (file:line)` |
| 后台线程崩 | `launcher.thread`（`threading.excepthook` 接管，带完整堆栈） |

> 日志保留 7 天，`logging_setup.cleanup_old_logs()` 启动时清。

---

## 10. 发布清单

- [ ] `main.py` 的 `APP_VERSION` 升版本；
- [ ] 四个页面 `--screenshot` 跑一遍，无 QML 报错；
- [ ] 更新 `docs/screenshots/` 里变化的截图；
- [ ] 插件有改动 → 升 `plugin.json` 版本、重新打包上传（第 5.4 节）、Gitee 去重；
- [ ] 索引 `marketplace.json` 的 `updated` 与 sha256 正确；
- [ ] `git status` 确认没混进 `config/`、`.msp/`、`log/`、`_chk_*.png`；
- [ ] 提交信息 `type(scope): 中文描述`。

---

## 11. 已知的坑（都踩过）

| 坑 | 现象 | 解法 |
|---|---|---|
| 上下文属性在模块组件里为 null | 绑定不生效、`TypeError` | 函数里读 + 本地属性 + Timer（2.3 节） |
| WebEngineView 不吃父级 `clip` | 圆角外面露直角 | `layer.enabled` + `roundmask.frag.qsb` 着色器裁 |
| venv 的 python.exe 是 stub | 杀进程后还活着 | `taskkill /T /F` |
| `runJavaScript` 带回调 | PySide6 崩溃（Shiboken 转换错误） | 用「页面写 title / 全局变量 + 定时读」的方式 |
| PowerShell `Set-Content -Encoding UTF8` 带 BOM | 正则/ast 报 `\ufeff` | `[System.IO.File]::WriteAllText(..., UTF8Encoding($false))` |
| Git 换行 | 文件“全部改动” | 提交前把 CRLF 归一化成 LF 再 `hash-object` |
| GitHub 连不上 | `Failed to connect github.com:443` | hosts 被加速器改成 `127.0.0.1`；先启动加速器，或注释掉 hosts 里那些行 |
| Gitee token 放 header | 401 | 必须放 JSON body 的 `access_token` |
| 市场包顶层不是插件 id | 安装被拒 | 打包时顶层目录必须是 `<id>/` |
| 重复的 Gitee 附件 | 一个 release 里多个同名 zip | 上传前先 `DELETE attach_files` 同名项 |

---

## 12. 仓库、密钥、外部资源

| 项 | 位置 |
|---|---|
| 启动器仓库 | `https://github.com/ClassAssistant/CA-Launch` |
| 课表仓库 | `https://github.com/ClassAssistant/Schedule4.0` |
| 市场服务端 | 本仓库 `market-worker/`（Cloudflare Worker `ca-market-admin`，`admin.raspiserve.top`，**当前公开上传**，见 5.3） |
| 市场存储 | Cloudflare R2 桶 `ca-market`（账号 `6655c3a6d86d64d521ea83b66c817cdb`） |
| 市场公网 | `https://dl.raspiserve.top` |
| Gitee 镜像仓库 | `class-assistant-update/ca-plugin-market` |
| 密钥 | `~/.secrets/cloudflare-api-token.txt`、`~/.secrets/gitee-ca-market.txt`（**不要提交**） |
| 上游可视化 | `https://github.com/WenJin6470/MSP-NodeNetworkVisualization` |

---

## 13. 接手第一周建议

1. 读第 2、3 章，跑起来，四个页面各截图一次；
2. 读第 6 章，打开 `自动化 → MSP 管理`，点开电子课表节点，对照 6.6 的表确认数据；
3. 用 6.8 的探针脚本直连 `schedule4`，调一次 `get-lesson-state`；
4. 做「班级设置」（第 7 章），它是独立小功能，适合熟悉代码风格；
5. 做自动化 P1~P3（第 8 章），从「能选触发器/动作」到「能真的调一次工具」。
