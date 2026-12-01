# 课堂助手启动器 · 界面骨架 v0.3

用 **PySide6 + QML** 还原 PCL2 的窗口形态：蓝色渐变标题栏 + 居中标签、背景图铺满整页、
左侧半透明面板 / 二级导航、白卡片压在图上，并带逐条入场动画。

**这一版只做界面，标签页里的功能一律没有接**：插件列表、市场卡片、MSP 节点、流程步骤都是写死的占位数据，按钮不触发任何逻辑。

![首页](docs/screenshots/home.png)

## 运行

```powershell
cd D:\DELL\Code\课堂助手\launcher
.\run.ps1            # 或双击 run.bat
```

依赖在 `launcher/.venv` 里（Python 3.14 + PySide6 6.12）。手工启动：

```powershell
.\.venv\Scripts\Activate.ps1
python main.py
```

⚠️ 不要用别的解释器跑：本机 `D:\p\python.exe` 是 Python 3.8，没有 PySide6。
编辑器里 `Ctrl+Shift+P` → Python: Select Interpreter → 选 `launcher\.venv\Scripts\python.exe`。

| 参数 | 作用 |
|---|---|
| `--page N` | 起始页：0 首页 / 1 插件 / 2 自动化 / 3 关于 |
| `--screenshot a.png` | 渲染截图后退出，配 `--offscreen` 可无窗口运行 |

## 页面结构

```
┌──────────────────────────────────────────────────────────────┐
│ 课 课堂助手  Launcher    首页  插件  自动化  关于       ─ □ ✕ │ 48px 渐变标题栏
├───────────────┬──────────────────────────────────────────────┤
│ 本地·在线      │                                              │
│ 插件加载状态   │           背景图（铺满整页）                    │
│  · 课表同步    │                                              │
│  · 课堂计时    │        ┌───────────┐                         │
│  · 作业收集    │        │  白卡片    │  ← 逐条自下而上入场       │
│  · 消息推送    │        └───────────┘                         │
│               │                                              │
│ [ 一键启动 ]   │                                              │
└───────────────┴──────────────────────────────────────────────┘
   336px 96% 白                    自适应
```

| 顶部标签 | 左侧二级导航 | 内容区 |
|---|---|---|
| 首页 | —（启动面板 + 背景图） | 左中（**按钮组上方区域居中**）：**班级图片 + 班级名下拉**；左下：**一键启动** + 两个次级按钮（**班级设置** / **自启动插件列表**）；右下：**插件加载状态**（对勾/叉 + 一句话，最多 4 行） |
| 插件 | 插件管理 / 插件市场 / **插件设置临时标签** | 已安装插件列表（来自 `plugins/`）/ 搜索 + 市场卡片 / 插件 HTML 设置页 |
| 自动化 | MSP 管理 / 自动化编辑 | 节点列表 / 步骤列表 + 流程画布 |
| 关于 | 关于 / 开源许可 | 版本信息 / 许可说明 |

其余页面：

| | |
|---|---|
| ![插件市场](docs/screenshots/market.png) | ![MSP 管理](docs/screenshots/msp.png) |
| ![自动化编辑](docs/screenshots/editor.png) | ![关于](docs/screenshots/about.png) |
| ![开源许可](docs/screenshots/license.png) | |

## 首页右下角的插件加载状态

由左下角「一键启动」触发（点一下才开始加载，不再自动跑）。

- 没有底板、没有边框，每行是 **对勾 / 叉 + 一句话**：`✓ 课表同步 加载成功`（绿勾） / `✗ 课堂计时 加载失败`（红叉）；
- **最多显示 4 行**，超出时只留最近 4 条；
- 全部加载完 → 清空逐条状态，**只留一句**「插件全部启动完成」；
- 中途失败 → 弹窗，标题「插件加载失败」，正文是 `插件名 + 原因简述`，两个按钮：
  **重新加载**（重跑这个插件，成功后继续） / **跳过**（记一条失败，继续后面的）。

演示数据里「课堂计时」第一次加载会失败（原因写的是"进程启动后 3 秒内没有响应握手"），
用来展示弹窗与两条分支；点「重新加载」后即可走通，最终落到「插件全部启动完成」。

| | |
|---|---|
| ![加载失败](docs/screenshots/loading-dialog.png) | ![全部完成](docs/screenshots/loading-done.png) |

## 插件系统

插件放在 `launcher/plugins/<id>/`，一个插件一个目录：

```
plugins/countdown/
├─ plugin.json          清单（必需）
├─ countdown.py         入口（目前只支持 Python 脚本）
├─ config.json          配置（宿主读写，运行时生成）
├─ icon.svg
├─ README.md
└─ settings/            设置页资源（settings.type = "html" 时）
   ├─ index.html
   ├─ style.css
   └─ app.js
```

`plugin.json` 关键字段：

| 字段 | 说明 |
|---|---|
| `id` | 必填，**必须与目录名一致**（`[a-z0-9_-]+`），也是接口里的插件标识 |
| `name` / `version` / `author` / `description` / `icon` | 展示用 |
| `entry` | 必填，入口文件（相对插件目录） |
| `runtime` | 目前只支持 `python` |
| `settings.type` | `html`＝宿主嵌入 HTML 设置页；`native`＝插件自带设置窗口（本期只登记，不跳转） |
| `settings.entry` | `html` 时的设置页入口 |

**设置页的两种形态**，由插件作者在清单里声明，启动器据此选择打开方式：

1. **html**（本项目的倒计时插件用的这种）：点插件管理里的「设置」，
   左侧导航会新建一个**临时标签**（右侧带 ×），标签里用 `QWebEngineView` 显示插件的 HTML 设置页；
2. **native**：插件自己弹设置窗口，启动器只负责调起它的入口（待实现）。

**设置页怎么和宿主通信**：启动器在 `127.0.0.1` 的随机端口上起一个只读本地服务，
把插件目录原样托管，页面与接口同源，作者直接 `fetch`：

| 接口 | 作用 |
|---|---|
| `GET /api/read?plugin=<id>` | 读配置（`plugins/<id>/config.json`） |
| `POST /api/write?plugin=<id>` | 保存配置（body 是 JSON） |
| `POST /api/run?plugin=<id>` | 启动插件 |
| `POST /api/stop?plugin=<id>` | 停止插件 |
| `GET /<id>/<路径>` | 插件目录里的静态文件 |

这样插件作者不用管跨域、也不用引入 `qwebchannel.js`；直接用浏览器打开
`settings/index.html` 时接口不可用，页面会自动降级成只读。

**设置的热更新**：保存设置后不需要重启插件。宿主只负责写 `plugins/<id>/config.json`
（与已有配置合并，不会丢掉插件自有字段），插件自己监听这个文件并在几百毫秒内应用新值——
倒计时插件就是年份、透明度立刻变。插件作者只需实现「读配置 → 应用」这一段。

**退出时的清理**：启动器退出（`aboutToQuit`）会调 `PluginStore.stopAll()` 收掉所有由它拉起的插件，
同时关掉设置页的本地服务。另外拉起插件时会带上 `--parent-pid <启动器 pid>`，
插件侧有看门狗兜底——即使启动器被任务管理器强杀，插件也会在 2 秒内自己退出。

**加一个插件** = 在 `plugins/` 下新建目录 + 写 `plugin.json` + 放入口文件（+ 可选设置页），
重启启动器后「插件管理」会自动列出来。

内置两个示例插件：

- **[倒计时](plugins/countdown/README.md)**——考试（高考 / 中考 / 期末考）或任意日期（春节 / 国庆），
  文字用 `{year}` `{days}` 等占位符自定义；
- **[自动关机](plugins/autoshutdown/README.md)**——到点弹窗提醒，20 秒可取消，倒计时结束自动关机。

| | |
|---|---|
| ![插件管理](docs/screenshots/plugins.png) | ![插件设置页](docs/screenshots/plugin-settings.png) |
| ![倒计时窗口](docs/screenshots/plugin-countdown.png) | ![节日倒计时](docs/screenshots/plugin-countdown-festival.png) |
| ![关机提醒](docs/screenshots/plugin-autoshutdown.png) | ![自动关机设置](docs/screenshots/plugin-autoshutdown-settings.png) |

## MSP 节点注册目录（约定）

**所有 MSP 节点的声明文件，一律放在启动器根目录下的 `.msp/nodes/`。**

```
launcher/
└── .msp/
    └── nodes/
        ├── autoshutdown.json     ← 自动关机插件
        ├── countdown.json        ← （以后）倒计时插件
        └── ...
```

一个节点一个文件，文件名就是节点 id，内容是节点自己写的：

```json
{
  "node_id": "autoshutdown",
  "endpoint": {
    "transport_type": "tcp",
    "address": { "host": "127.0.0.1", "port": 12326 }
  },
  "timestamp": 1796103525.49
}
```

| 字段 | 含义 |
|---|---|
| `node_id` | 节点 id，决定文件名，也是别的节点调用它时用的名字 |
| `endpoint` | 传输类型 + 地址端口（端口每次启动随机分配） |
| `timestamp` | 最后续租时间（Unix 秒），用来判断节点是否还活着 |

### 规矩

1. **不要再用 `~/.msp/nodes`**。改到项目内，换机器、打包分发时节点列表跟着走，也方便排查；
2. **代码里不要手写路径**，统一用 `msp_paths.py`：

   ```python
   from msp_paths import nodes_dir

   node = MSPNode("my_node", preset=Preset.LOCAL_TOOL,
                  nodes_dir=nodes_dir())
   ```

3. 插件里引用它（插件在 `plugins/<id>/` 下，往上两层是启动器根目录）：

   ```python
   import sys
   from pathlib import Path
   sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
   from msp_paths import nodes_dir
   ```

4. `.msp/` **不入库**（在 `.gitignore` 里）——里面是端口和续租时间，每次运行都变；
5. 节点正常退出时会删掉自己的声明文件；被强杀会留下过期文件，可视化图上 60 秒后自动标成离线，不影响使用。

### 可视化页读的就是这个目录

### 节点详情里的「能力 / 工具」

声明文件只有 `node_id / endpoint / timestamp`，不含"提供了哪些工具"。所以启动器会按插件清单生成一份 overlay：

```json
// plugins/<id>/plugin.json
"msp": { "node": "autoshutdown", "tools": ["shutdown"] }
```

启动器启动可视化服务前，把这些汇总成 `config/mspgraph-overlay.json`，再用
`overlay` 字段交给 msp-graph；点开节点就能看到 **能力 / 工具**、显示名和简介。

**外部客户端要能看到这些节点，必须把 `nodes_dir` 指到同一个目录**：

```python
from msp import MSPNode, Preset
client = MSPNode("my_client", preset=Preset.LOCAL_AI,
                 nodes_dir=r"<启动器>\.msp\nodes")   # 不写就用 ~/.msp/nodes，会找不到
```
自动化 → MSP 管理 里的节点图，数据源指向 `.msp/nodes`：

```json
"sources": [{ "name": "本机 MSP 节点", "type": "dir", "path": "<启动器>/.msp/nodes" }]
```

所以新节点只要按上面的规矩注册，重启启动器（或点「重新扫描」）就会出现在图里。
## 插件市场（接 Cloudflare R2）

插件页 → 插件市场 现在直接读 Cloudflare 上的索引，不再是占位：

```
https://dl.raspiserve.top/index/marketplace.json     ← R2 上的索引（3 个插件）
```

| 能力 | 实现 |
|---|---|
| 拉列表 | `market.Market.refresh()` 后台线程 GET 索引，UI 每 400ms 轮询 `stateJson` |
| 安装 / 更新 | 下载 zip → 校验 sha256 → 检查包结构（顶层目录必须等于插件 id）→ 解压到 `plugins/<id>/` |
| 更新保留配置 | 解压前备份旧目录，新包里没有的文件（如 `config.json`、`log/`）原样保留 |
| 下载源 | 先 R2，失败自动回退 Gitee release 镜像 |
| 状态 | 未安装 / 已安装 / 可更新（版本号不同时显示「更新」） |

发布新包：打包成 `<id>-<版本>.zip`（顶层目录 `<id>/`）→ 上传 R2 →
可选镜像到 Gitee release → 重建索引。
## MSP 管理（嵌入节点图）

自动化 → MSP 管理 里嵌的是 [msp-graph](../../msp-graph) 的 HTML 实现：启动器会在后台起一个
**agent 角色**的 msp-graph 服务，然后把它当成网页显示在启动器里。

- 数据源：`.msp/nodes`（项目内的节点声明目录，见上面「MSP 节点注册目录」）→ 我们自己的插件节点（如 `autoshutdown`）会出现在图里；
- 端口：`127.0.0.1` 上随机挑空闲端口，不占用固定端口；
- 只读：不写节点配置、不执行写操作，状态只代表 TCP 可达；
- 「重新扫描」= 重启这个本地服务；
- 起不来时页面显示状态和「重试」，日志在 `config/mspgraph-agent.log`；
- 圆角用窗口那套 SDF 着色器裁（`roundmask.frag.qsb` + `layer.enabled`）：`WebEngineView` 不吃父级的 `clip`，
  必须把整块内容渲进 layer 再遮罩，否则网页的白底会从圆角处露出来；
- 源码来自上游仓库 [MSP-NodeNetworkVisualization](https://github.com/WenJin6470/MSP-NodeNetworkVisualization)
  的 `HTML/` 目录，放在 `tools/mspgraph/`（去掉 docs/tests/deploy 和 `__pycache__`）。

### 上游更新了怎么同步

```powershell
python tools/sync_mspgraph.py --check        # 只看上游有没有新提交
python tools/sync_mspgraph.py                # 有更新就拉下来覆盖 tools/mspgraph
python tools/sync_mspgraph.py --from-local D:\DELL\Code\课堂助手\msp-graph   # 网络不通时走本地克隆
```

脚本只拷 `server.py / topology.json / README.md / mspgraph / web / config`，
同步后把提交号写进 `tools/mspgraph/VENDORED.json`，下次比对用。
**不要直接改 `tools/mspgraph/` 里的文件**，改了下次同步会被覆盖。

进程清理走了两层：正常退出靠 `aboutToQuit`；启动器被强杀时靠 Windows **Job 对象**
（`KILL_ON_JOB_CLOSE`），句柄一关系统自动收掉子进程树。
## 启动器的设置（更多 → 启动器的设置）

顶部最后一个标签是「更多」，左侧导航在原有的 关于 / 开源许可 下面多了一项 **启动器的设置**：

| 选项 | 作用 |
|---|---|
| **开机自启动** | 登录 Windows 后自动打开启动器。写的是当前用户的注册表启动项 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`，不需要管理员权限；面板里会显示实际写入的命令行 |
| **启动后直接进托盘** | 启动器打开时，如果「自启动插件列表」里有插件，就把窗口收进右下角托盘，只把插件拉起来 |

**什么时候仍然会显示窗口**（三条回退，缺一不可）：

1. 关掉了插件自启动（`config/autostart.json` 的 `enabled` 为 false）；
2. 自启动清单是空的；
3. **有插件启动失败**（失败对话框弹出的同时，主窗口会被叫出来）。

托盘图标：单击 / 双击 = 显示主窗口；右键菜单 = 显示主窗口 / 退出。

> 实现细节：`config/launcher.json` 保存这两个选项；托盘用 QML 的 `Qt.labs.platform.SystemTrayIcon`；
> 窗口的 `visible` 绑定到 `Runtime.startHidden`，`Win.showMainWindow()` 会把 `hiddenAtBoot` 置 false 并显示窗口。
## 日志

启动器自己带一套日志（参考课表的做法），写在 `log/` 下：

```
launcher/log/launcher_2026-12-01.log
```

| 项 | 说明 |
|---|---|
| 分文件 | 每天一个，文件名 `launcher_YYYY-MM-DD.log` |
| 格式 | `2026-12-01 21:29:43 [INFO   ] launcher.plugins: 插件已启动：countdown（pid=30864）` |
| 级别 | 文件 INFO，控制台 INFO（带 ANSI 颜色；`pythonw` 无控制台时自动跳过） |
| 保留 | 默认 7 天，启动时自动清理过期文件 |
| 编码 | UTF-8（控制台也会先切成 UTF-8，避免中文报 UnicodeEncodeError） |

**记什么**：程序启动/退出、QML 加载失败、插件启动/停止/打开设置页、插件市场拉取与安装、
可视化服务启动/就绪/异常退出。

**QML 的报错也会进日志**：通过 `qInstallMessageHandler` 挂到 `qt` 这个 logger 上，
所以插件设置页里的 JS 报错（`file:///... TypeError`）在日志里也能查到，不只是闪一下控制台。

实现见 `logging_setup.py`，在 `main()` 最开始调用 `setup_logging(BASE_DIR / "log")`。
## 动效

进入页面（或切换顶部标签 / 二级标签）时：

1. **左侧导航条**：每一条从左侧 18px 外滑入并淡入，按顺序错开 **55ms**；
2. **右侧内容**：每一条从下方 14px 上浮并淡入，按顺序错开 **50ms**；
3. 单条动画 **280ms**，缓动 `OutCubic`（对应 PCL 的 `AniEaseOutFluent`）。

**只切左侧二级标签时**（如插件页里点「插件市场」）：左栏保持不动、不重放，
只有右侧内容重放这套入场，并附带一个 `0.988 → 1` 的轻微弹入（200ms）。

其余交互：

| 位置 | 做法 | 时长 / 曲线 |
|---|---|---|
| 顶部标签 | 选中项出现白色药丸底（PCL 的 MyRadioButton 那样），淡入 + 0.92→1 放大 | 150 / 170 ms |
| 页面切换 | 淡入淡出，进入页压在旧页上方 | 190 ms `OutCubic` |
| 二级导航切换 | 同页内两块内容交叉淡入 | 180 ms `OutCubic` |
| 二级导航选中 | 左侧指示条 0 → 18px，文字/图标转主色 | 200 ms `OutCubic` |
| 按钮 | hover 变色、按下缩到 0.985 | 120 / 90 ms |
| 开关 | 滑块位移 + 轨道变色 | 200 ms `OutCubic` |
| 窗口圆角 | 最大化 / 还原时圆角过渡 | 120 ms |
| 加载中状态 | 进度条透明度呼吸（纯装饰） | 900 ms 往返 |

## 颜色（按 PCL 截图逐像素取样）

| 位置 | 颜色 |
|---|---|
| 标题栏 | 横向渐变：两端 `#106AC4` → 中间 `#1378DC` |
| 主色（按钮/开关/选中） | `#1370F3`（PCL 的 ColorBrush3）、深色态 `#0B5BCB` |
| 左侧面板 | 首页与各级导航统一 `#E6FFFFFF`（90% 白），每个页面左侧都是这一档半透明 |
| 浅色强调底 | `#EAF2FE` / `#D5E6FD` |
| 分隔线 / 描边 | `#EDF1F6` / `#E3E8EF` |

取样方法：把 PCL 截图读进 QImage，逐点取 RGB（标题栏沿横向取 7 个点、沿纵向取 13 个点，
确认是"中间亮、两端暗"的横向渐变；左侧面板在绿背景上取到 `#F7FBF5`，反推出约 96% 白）。

## 目录结构

```
launcher/
├─ main.py                  入口：QGuiApplication + QQmlApplicationEngine + 窗口控制器
├─ run.ps1 / run.bat        固定用 .venv 的解释器启动
├─ requirements.txt
├─ assets/background.png     程序生成的占位背景
├─ assets/class.png          程序生成的班级图片占位（480×480，四角透明圆角）
├─ tools/make_background.py  背景图生成脚本（QPainter 画等距方块）
├─ tools/make_class_image.py 班级图片生成脚本（可换成真实班级照）
├─ plugin_store.py          插件扫描 / 配置读写 / 进程管理 / 设置页本地托管
├─ launcher_settings.py      开机自启动 / 启动后进托盘
├─ autostart_store.py        自启动插件列表
├─ msp_paths.py              MSP 节点注册目录（唯一的路径定义）
├─ msp_graph_host.py         托管 msp-graph 的 agent 服务
├─ .msp/nodes/               MSP 节点的注册文件（运行时生成，不入库）
├─ plugins/                 已安装的插件（一个插件一个目录）
│  ├─ countdown/            示例插件：通用倒计时（考试 / 节日）
│  ├─ autoshutdown/         示例插件：自动关机（定时 + 20 秒可取消提醒）
│  └─ （电子课表不随本仓库分发，从插件市场安装）
├─ tools/mspgraph/           上游 msp-graph 的 HTML 实现（同步自 GitHub）
├─ tools/sync_mspgraph.py    同步上游 msp-graph 的脚本
├─ tools/build_shaders.ps1   把 roundmask.frag 编译成 .qsb
├─ qml/Launcher/roundmask.frag      圆角裁切着色器源码
├─ qml/Launcher/roundmask.frag.qsb  编译产物（qsb --qt6）
├─ qml/Launcher/
│  ├─ qmldir                模块声明（Launcher 1.0）
│  ├─ Main.qml              窗口：阴影边距、圆角、标题栏、四个页面、缩放热区
│  ├─ Theme.qml             颜色 / 尺寸 / 节奏单例
│  ├─ TopBar.qml            标题栏：Logo、居中标签、滑动指示条、窗口按钮
│  ├─ TabButton.qml         单个标签（无边框，只变字色）
│  ├─ Reveal.qml            入场容器：按 index 依次滑入淡入
│  ├─ SideBar.qml SideItem.qml  页面左侧二级导航（自带逐条入场 + replay()）
│  ├─ PButton.qml PCard.qml Switch.qml Icon.qml WindowButton.qml
│  └─ HomePage / PluginPage / AutomationPage / AboutPage
├─ docs/screenshots/
├─ docs/技术方案.md          技术方案：插件设置形态、MSP 选型、PCL 复刻结论
└─ pcl参考/                  PCL2 源码，仅作参考，不参与构建
```

## 设计说明

**1. 与 PCL 的关系**

布局、间距、颜色、动效节奏参考 PCL2 的源码与截图（`pcl参考/PCL-main`）：
标题栏 48px、窗口圆角 6px、启动面板约 300px、主色 `#1370f3`、动画 150–300ms + OutFluent 缓动，
都在 `FormMain.xaml` / `Application.xaml` / `PageLaunchLeft.xaml` 与各处 `AniStart` 调用里核过。
代码为独立实现，未复制其源码、图片、图标。

> 圆角这里取了 **12px**（PCL 原版 6px）：PCL 窗口只有 850px 宽，6px 够用；
> 本窗口默认 1120px，6px 在小尺寸缩放下几乎看不出圆角，所以按比例放大并加了两层投影。

## 窗口圆角与投影

窗口是 `FramelessWindowHint` + 透明背景，内容放在带 `radius` 的 `Rectangle` 里，外面留 10px 给两层投影。

注意：**`clip: true` 只裁剪矩形**，`radius` 不会裁剪子项——标题栏、背景图会把四个角重新涂成直角。
所以卡片上挂了 `layer.enabled: true`，并用一个自定义着色器按**圆角矩形的距离场（SDF）**计算覆盖率：

```qml
layer.effect: ShaderEffect {
    fragmentShader: Qt.resolvedUrl("roundmask.frag.qsb")
    property real cardWidth: card.width
    property real cardHeight: card.height
    property real cornerRadius: card.radius
}
```

着色器源码是 `qml/Launcher/roundmask.frag`，边缘走 1px 的 `smoothstep`，得到平滑的弧线。
Qt 6 不再支持内联 GLSL 字符串，必须先用 qsb 编译成 `.qsb`：

```powershell
.\tools\build_shaders.ps1        # 改过 .frag 之后跑一次
```

> 为什么不直接用 `MultiEffect` 的 `maskEnabled`：它的遮罩是**阈值判定**，会把圆角纹理里的
> 抗锯齿梯度抹平成台阶，放大看是明显的锯齿。SDF 是按几何覆盖率算的，边缘和 WPF（PCL 的做法）一个级别。

最大化时圆角与投影一起归零。

**2. 背景图是程序画的**

`tools/make_background.py` 用 QPainter 画等距方块 + 渐变，输出 `assets/background.png`。
换真图时只改这一个文件，QML 里只有一处 `source:` 引用。

**3. 入场动画怎么接**

`Reveal` 负责非列表元素（标题、按钮、面板），列表项则在各自 delegate 里实现 `playReveal()`；
页面暴露 `replay()`，由 `active`（顶部标签激活）和 `subIndex`（二级标签切换）触发重放。

## 修复记录

| 问题 | 原因 | 处理 |
|---|---|---|
| 窗口四角看起来是直角 | Qt Quick 的 `clip: true` 只做**矩形**裁剪，卡片的 `radius` 挡不住标题栏、背景图这些子项——它们按矩形把圆角区域又涂满了（桌面取样：蓝条 `#106AC4` 出现在圆角弧线之外） | 给卡片加 `layer.enabled` + `MultiEffect` 圆角遮罩，把整棵子树按形状裁一次；桌面取样验证四角 2/8/12px 处均为背景色、16px 处才是内容色 || 点「最大化」全屏后，再点无法还原 | `toggleMaximize()` 里用 `visibility() == Qt.WindowMaximized` 判断；`visibility()` 返回的是 `Qt.WindowState`，而 `Qt.WindowMaximized` 属于 `Qt.WindowType`，两者在 PySide6 中不是同一枚举，比较恒为 `False`，于是第二次仍走"最大化"分支 | 改为 `windowState() & Qt.WindowState.WindowMaximized`，实测最大化/还原都能正确切换 |
## 下一步（还没做）

- 首页「一键启动」接真实启动流程
- 插件管理读写真实插件清单、插件市场接网络
- MSP 管理接 `MSPNode`（发现 / 工具列表），自动化编辑接流程模型
- 设置持久化（主题、窗口尺寸、上次页面）
