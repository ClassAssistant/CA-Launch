# 课堂助手启动器

> 面向教室一体机的插件化桌面启动器：把课堂要用的工具收进一个窗口，一键拉起来。

用 **PySide6 + QML** 还原 PCL2 的窗口形态——蓝色渐变标题栏、背景图铺满、左侧半透明面板、白卡片压在图上，
并带逐条入场动画。功能上是**插件宿主**：插件从市场下载、按清单启动、可以把自己挂成 MSP 节点供其它程序调用。

![首页](docs/screenshots/home.png)

| | |
|---|---|
| PySide6 6.12 / Qt 6.12 | Python 3.14 |
| Windows 10/11 · 触摸友好 | MIT License |

---

## 目录

- [它是什么](#它是什么)
- [运行](#运行)
- [界面](#界面)
- [插件系统](#插件系统)
- [插件市场](#插件市场)
- [MSP 节点](#msp-节点)
- [自动化](#自动化)
- [日志](#日志)
- [启动器的设置](#启动器的设置)
- [目录结构](#目录结构)
- [开发约定](#开发约定)

---

## 它是什么

| 能力 | 说明 |
|---|---|
| 🚀 **一键启动** | 首页「一键启动」按自启动清单依次拉起插件，右下角实时显示每一条的加载结果 |
| 🧩 **插件管理** | 列出 `plugins/` 下的插件，可启用/停用、单独启动、打开设置 |
| 🛒 **插件市场** | 从 Cloudflare R2 拉索引，下载后校验 sha256 再安装；Gitee 作国内镜像 |
| 🌐 **MSP 节点** | 插件可以注册成 MSP 节点，对外提供工具、广播信号；这里能看节点图与每个节点的能力清单 |
| ⚙️ **启动器设置** | 开机自启动（HKCU Run 键）、启动后直接进托盘 |
| 📝 **日志** | 按天写 `log/launcher_日期.log`，插件启停、市场、可视化、QML 报错、线程异常都在里面 |

配套项目：

| 项目 | 仓库 |
|---|---|
| 电子课表（独立插件） | `github.com/ClassAssistant/Schedule4.0` |
| 插件市场服务端（Cloudflare Worker） | 本仓库 `market-worker/` |
| 插件市场索引 | `https://dl.raspiserve.top/index/marketplace.json` |

---

## 运行

```powershell
cd D:\DELL\Code\课堂助手\launcher
.\run.ps1            # 或双击 run.bat
```

依赖装在 `launcher/.venv`（Python 3.14 + PySide6 6.12）。手工启动：

```powershell
.\.venv\Scripts\Activate.ps1
python main.py
```

> ⚠️ 用 `launcher\.venv\Scripts\python.exe`，不要用系统里其它 Python——
> 比如本机 `D:\p\python.exe` 是 3.8，没有 PySide6。

### 命令行参数

| 参数 | 作用 |
|---|---|
| `--page N` | 起始页：`0` 首页 / `1` 插件 / `2` 自动化 / `3` 关于 |
| `--screenshot a.png` | 渲染一帧后退出，常用于改完界面自测 |
| `--screenshot-delay N` | 截图前等待毫秒数（默认 900） |
| `--offscreen` | 用 offscreen 平台无窗口渲染 |

---

## 界面

```
┌──────────────────────────────────────────────────────────────┐
│ 课 课堂助手  Launcher    首页  插件  自动化  关于       ─ □ ✕ │ 48px 渐变标题栏
├───────────────┬──────────────────────────────────────────────┤
│ 班级图片       │                                              │
│ 班级下拉       │           背景图（铺满整页）                    │
│               │                                              │
│ [ 一键启动 ]   │        ┌───────────┐                         │
│ 自启动列表     │        │  白卡片    │  ← 逐条自下而上入场       │
│ [班级设置][自启动插件列表] │        └───────────┘                         │
└───────────────┴──────────────────────────────────────────────┘
     336px 96% 白                    自适应
```

| 顶部标签 | 左侧二级导航 | 内容区 |
|---|---|---|
| 首页 | —（启动面板 + 背景图） | 班级图片与下拉；左下「一键启动」+「班级设置」「自启动插件列表」；右下插件加载状态 |
| 插件 | 插件管理 / 插件市场 / 插件设置临时标签 | 已安装插件列表 / 市场卡片 / 插件设置页 |
| 自动化 | MSP 管理 / 自动化编辑 | 节点图（msp-graph）/ 流程编辑（未开发） |
| 关于 | 关于 / 开源许可 / 启动器的设置 | 版本与运行环境 / 许可 / 自启动与托盘 |

其余页面：

| | |
|---|---|
| ![插件管理](docs/screenshots/plugins.png) | ![插件市场](docs/screenshots/market.png) |
| ![MSP 管理](docs/screenshots/msp.png) | ![自动化编辑](docs/screenshots/editor.png) |
| ![关于](docs/screenshots/about.png) | ![开源许可](docs/screenshots/license.png) |

---

## 插件系统

插件就是一个目录，`plugins/<id>/plugin.json` 描述它自己：

```jsonc
{
  "id": "countdown",
  "name": "倒计时",
  "version": "1.1.1",
  "author": "课堂助手",
  "description": "悬浮窗倒计时……",
  "icon": "icon.svg",
  "runtime": "python",
  "entry": "countdown.py",
  "settings": { "type": "html", "entry": "settings/index.html", "title": "倒计时" },
  "tags": ["课堂", "倒计时"]
}
```

| 字段 | 说明 |
|---|---|
| `entry` | Python 入口脚本（用当前启动器的 Python 解释器跑） |
| `settings.type` | `html`：插件内 HTTP 服务托管设置页，启动器用 WebEngine 打开；`native`：插件自己开窗口 |
| `settings.entry` / `settings.args` | `native` 时的入口与参数，例如课表用 `main.py --settings` 只开设置窗 |
| `parentPid` | 默认 `true`，启动器会把 `--parent-pid` 传给插件用于同生共死；插件自己管生命周期时设 `false` |
| `msp` | `{ "node": "节点 id", "tools": ["工具名"] }`，声明自己会注册的 MSP 节点 |

**启动与停止**：`plugin_store.py` 用 `subprocess` 拉起插件，进程树用 `taskkill /T /F` 收掉；
同一插件的设置窗口单独记一份，已开着就不会开第二个。

插件可以自带配置（`plugins/<id>/config.json`）和日志（`plugins/<id>/log/`），这些都不入库。

---

## 插件市场

主源是 Cloudflare R2，Gitee 仓库做国内镜像（启动器先试主源，失败再试镜像）。

```
https://dl.raspiserve.top/index/marketplace.json      # 索引
https://dl.raspiserve.top/packages/<id>/<ver>/<id>-<ver>.zip
```

索引条目：

```jsonc
{
  "id": "schedule", "name": "电子课表", "version": "4.1.0",
  "summary": "...", "author": "课堂助手", "tags": ["课表", "课堂"],
  "settings": { "type": "native" },
  "size": 289269, "sha256": "cdcf2046…",
  "package": { "url": "https://dl.raspiserve.top/packages/schedule/4.1.0/schedule-4.1.0.zip",
               "provider": "r2" },
  "mirrors": [{ "provider": "gitee", "url": "https://gitee.com/…/schedule-4.1.0.zip" }],
  "published": "2026-12-02"
}
```

**安装流程**：下载 → 校验 `sha256` → 检查包结构（顶层目录必须等于插件 id、拒绝 `..` 路径）→ 解压到 `plugins/<id>/`。
更新时先备份旧目录，安装完成后再把「新包里没有、但旧目录里有」的文件放回去（比如用户的 `config.json`）。

市场服务端在 `market-worker/`（Cloudflare Worker + R2），上传接口受 Cloudflare Access 保护，
上传页支持「新插件 / 更新插件」两种模式，并会自动把包镜像到 Gitee Release。

---

## MSP 节点

MSP 是插件的进程间通信协议：插件可以对外**提供工具**（被别人调用）和**广播信号**（主动推送）。

### 注册目录（约定）

所有节点的声明文件一律放在启动器根目录的 `.msp/nodes/`，不要用 `~/.msp`。
代码里统一走 `msp_paths.nodes_dir()`：

```python
BASE_DIR = Path(__file__).resolve().parent      # 启动器根目录
nodes_dir() -> BASE_DIR / ".msp" / "nodes"
```

插件目录下的 `.msp/nodes` 只有在该插件**不在启动器里跑**时才用得到。

### 节点图

`自动化 → MSP 管理` 嵌入的是上游 [MSP-NodeNetworkVisualization](https://github.com/WenJin6470/MSP-NodeNetworkVisualization)
的 HTML 快照（`tools/mspgraph/`）。启动器用空闲端口起一个 agent 服务，把节点图和能力清单叠上去：

- 节点名 / 简介 / 工具列表来自各插件 `plugin.json` 的 `msp` 段；
- 节点退出后声明文件会保留，图里显示为「离线」而不是直接消失（`remove_after` 设成 7 天）；
- 点节点弹出的详情面板里，会额外列出该节点的**对外功能**（工具的参数与返回值）和**对外信号**（触发时机与载荷），
  数据由 `node_api.py` 从插件的 `Config/msp/catalog.json`、`Config/event_rules.json` 里汇总。

> 不要直接改 `tools/mspgraph/`：那是上游快照，一同步就会被覆盖。
> 只是 UI 微调 → 在 `AutomationPage.qml` 里注入 CSS / JS；功能改动 → 去上游仓库改，再 `python tools/sync_mspgraph.py`。

---

## 自动化

「自动化编辑」页目前是占位。规划中的形态：把节点的工具拖进流程、串成「到点 → 调用工具 → 广播信号」的步骤。
节点详情里已经能看到每个工具的参数与返回值，就是为了这一步做准备。

---

## 日志

启动器自带一套日志（参考课表的做法），写在 `log/` 下：

```
log/launcher_2026-12-03.log
```

| 项 | 说明 |
|---|---|
| 分文件 | 每天一个，`launcher_YYYY-MM-DD.log` |
| 格式 | `2026-12-03 21:29:43 [INFO   ] launcher.plugins: 插件已启动：countdown（pid=30864）` |
| 级别 | 文件 INFO，控制台 INFO（带颜色；`pythonw` 无控制台时自动跳过） |
| 保留 | 默认 7 天，启动时清理过期文件 |
| 编码 | UTF-8（控制台先切成 UTF-8，避免中文报错） |

记什么：

| logger | 内容 |
|---|---|
| `launcher` | 启动参数、程序目录、主窗口创建、退出、QML 加载失败 |
| `launcher.plugins` | 插件启动/停止（带 pid）、打开独立设置页 |
| `launcher.market` | 索引拉取成功/失败、安装完成、安装失败原因 |
| `launcher.mspgraph` | 可视化服务启动、就绪 URL、意外退出 |
| `qt` | Qt / QML 的警告与错误（`qInstallMessageHandler` 接管） |
| `launcher.thread` | 后台线程未捕获异常（`threading.excepthook` 接管） |

实现见 `logging_setup.py`，`main()` 一开始就调用 `setup_logging(BASE_DIR / "log")`。

---

## 启动器的设置

在 `关于 → 启动器的设置`：

| 项 | 说明 |
|---|---|
| **开机自启动** | 写 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`，不需要管理员权限 |
| **启动后直接进托盘** | 仅当自启动清单非空且至少有一个插件成功启动时才收进托盘；关掉自启动 / 清单为空 / 插件启动失败都会正常显示窗口 |

---

## 目录结构

```
launcher/
├─ main.py                  # 入口：窗口、上下文属性、启动流程
├─ plugin_store.py          # 插件扫描 / 启动 / 停止 / 设置页 HTTP 服务
├─ market.py                # 插件市场客户端（索引、下载、校验、安装）
├─ node_api.py              # 节点能力清单（工具/信号说明，供详情页注入）
├─ msp_graph_host.py        # 托管 msp-graph agent，生成节点图配置与 overlay
├─ msp_paths.py             # MSP 节点注册目录（唯一来源）
├─ autostart_store.py       # 自启动清单
├─ launcher_settings.py     # 启动器设置（自启动、托盘）
├─ logging_setup.py         # 日志：按天文件 + 控制台彩色 + Qt/线程异常
├─ qml/Launcher/            # 界面（QML）
│   ├─ Main.qml             # 主窗口、标题栏、页面切换
│   ├─ HomePage.qml         # 首页
│   ├─ PluginPage.qml       # 插件管理 / 插件市场 / 插件设置
│   ├─ AutomationPage.qml   # MSP 管理 / 自动化编辑
│   ├─ AboutPage.qml        # 关于 / 开源许可 / 启动器的设置
│   └─ components/          # PCard、PButton、Reveal、SideBar、Switch…
├─ plugins/                 # 已安装插件（市场装的也在这里）
├─ market-worker/           # 插件市场服务端（Cloudflare Worker + R2）
├─ tools/mspgraph/          # msp-graph 上游快照（只读）
├─ docs/screenshots/        # README 用的截图
├─ config/                  # 运行时配置（不入库）
├─ .msp/nodes/              # MSP 节点声明（不入库）
└─ log/                     # 日志（不入库）
```

---

## 开发约定

（摘自 `AGENTS.md`，给贡献者）

1. **每次改代码都要提交**：改完 → 自测 → `git commit`，提交信息 `type(scope): 中文描述`（`feat`/`fix`/`refactor`/`docs`/`chore`/`perf`）。默认只在本地提交，用户明确要求时才 push。
2. **改完要验证**：QML 改动跑 `python main.py --page <0-3> --screenshot _chk.png`，确认没有 `file:// ... TypeError`；插件改动带 `--dry-run` 跑一遍。
3. **不要提交运行时产物**：`.venv/`、`__pycache__/`、`config/`、`.msp/`、`log/`、`_shot_*.png`、`_chk_*.png`、`plugins/*/config.json`、`*.token`。
4. **MSP 节点目录**：一律 `<启动器根目录>/.msp/nodes/`，走 `msp_paths.nodes_dir()`。
5. **第三方代码**：`tools/mspgraph/` 不要直接改，见上文「节点图」。

---

## 已知限制

- 自动化编辑页还没做，只能看图、看能力清单；
- 插件只能在 Windows 上跑（进程树用 `taskkill`）；
- 日志保留天数固定 7 天，暂未做成设置项。

---

## 交接与开发文档

- 📘 **[docs/HANDOVER.md](docs/HANDOVER.md)** —— 交接文档：代码结构、插件系统、插件市场、
  **MSP 管理（含节点能力清单与自动化对接）**、待完成功能（班级设置 / 自动化编辑）的实现建议、踩坑记录。

