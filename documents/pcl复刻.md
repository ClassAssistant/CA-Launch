# 课堂助手启动器技术方案总结

> 本文档汇总了关于课堂助手启动器插件设置方案、MSP 通讯协议选型、PCL 启动器开源情况以及用 Python 复刻其界面/UI/动画的讨论结论，供后续开发决策与实施参考。
>
> **核对记录（2026-11-20）**：第三章已对照官方规范修订 `2026-10-10`、文档站 `msp-site`（`main @ f717a03`，2026-11-01）与 PyPI `msp-py 0.1.0a2`（2026-11-07）重新核校。标 ⚠️ 处为对原结论的修正；版本与生态现状见 [§3.9](#39-版本与生态现状2026-11-20-核对)。

---

## 一、项目背景

- 课堂助手软件需要一个**启动器**，使用 **Python** 开发。
- 未来将有大量插件，插件语言可能包括 **Python、C++、C#、C、Java** 等；当前实际插件语言为 **Python 和 C++**。
- 每个插件都有各自的设置页。
- 团队已决定在项目中**深度使用 MSP 协议**，因为该协议由团队其中一位插件作者开发。

---

## 二、插件设置页方案对比

### 方案一：每个插件独立打开设置窗口

**优点**

- 插件自治性最强：各语言可用自己熟悉的技术栈实现设置界面（C# 用 WPF/WinForms，Java 用 Swing/JavaFX，C++ 用 Qt，Python 用 PyQt/Tkinter）。
- 设置页崩溃不易拖垮启动器：独立窗口通常意味着独立进程或独立事件循环。
- 开发边界清晰：插件作者无需学习启动器的 UI 框架，也无需遵守启动器对 HTML 资源路径、CSP 或安全策略的限制。

**缺点**

- 用户体验碎片化：各插件窗口样式、尺寸、交互习惯不一致，用户需在多个窗口间切换，启动器无法形成统一“设置中心”心智模型。
- 跨语言“启动设置窗口”的协议成本被低估：Python 启动器要拉起 C++/Java 插件并管理窗口生命周期、关闭回调、设置保存状态，成本较高。
- 多语言 UI 一致性不可控：主题、语言、DPI 缩放各自为政，维护和验收成本随插件数量线性增长。

**适用判断**

适合插件数量少、插件作者即团队自身、对 UI 一致性要求不高的早期阶段；一旦插件生态开放给第三方，UI 碎片化会成为主要矛盾。

---

### 方案二：左侧导航栏 + 内嵌 HTML 标签页

**优点**

- 统一设置中心心智模型：左侧导航列出插件，右侧加载对应 HTML 设置页，体验接近现代桌面软件的“设置面板”。
- 设置 UI 与插件后端语言解耦：设置页是 HTML/CSS/JS，插件后端可用任意语言。
- 技术路径成熟：Python 侧用 PyQt/PySide 的 `QWebEngineView` 嵌入本地 HTML，通过 `QWebChannel` 建立 JS 与 Python 双向通信，是 Qt 生态中验证过的混合桌面开发模式。
- 设置页分发与版本管理简单：每个插件设置页就是一组 HTML/CSS/JS 资源，随插件打包，启动器按清单加载入口 HTML 即可。

**缺点与风险**

- **CORS 与本地资源加载陷阱**：`QWebEngineView` 用 `file://` 加载本地 HTML 时，同源策略可能拦截本地 JS/CSS 跨文件调用，需显式调整 `QWebEngineSettings` 或使用自定义 scheme，否则会出现“HTML 打开但脚本不执行、资源 404”。
- **多标签资源开销**：每个 `QWebEngineView` 实例底层对应 Chromium 渲染上下文；若为每个插件设置页创建常驻实例，内存随插件数量上升。应共享 `WebEngineProfile`，或只保留当前激活页，切换时销毁/重建。
- **通信链路变长**：JS 只能直接调用 Python 侧通过 `QWebChannel` 暴露的对象；真正插件逻辑在 C++/Java/C# 进程中。链路为：**JS → QWebChannel → Python 启动器 → IPC/RPC → 插件进程**。启动器必须承担通信代理角色。

**适用判断**

在用户体验和 UI 统一性上明显占优，代价是启动器需承担 WebEngine 资源管理和“Web ↔ Python ↔ 多语言插件”的通信代理职责。

---

### 推荐架构：方案二的前端形态 + 方案一的后端自治

核心思路：**启动器只负责“壳”，插件后端保持语言自由，通过标准 IPC 与启动器通信。**

1. **启动器负责壳**：左侧导航、标签容器、`QWebEngineView` 创建与销毁、主题与语言注入。设置页 HTML 由插件提供，启动器定义**设置页清单规范**（入口文件、图标、显示名称、支持语言）。
2. **QWebChannel 只暴露最小设置接口**：不暴露插件业务 API。Python 侧注册通用 `PluginSettingsBridge`，提供 `get(key)`、`set(key, value)`、`on(event, callback)` 等最小原语。
3. **插件后端通过标准 IPC 与启动器通信**：启动器作为代理，将 JS 的 `set` 请求转发给插件进程；插件状态变更通过 IPC 通知启动器，再经 QWebChannel 推回 JS。插件后端语言完全自由，启动器只依赖与语言无关的 IPC 契约。
4. **设置页生命周期与标签切换绑定**：只有当前激活标签保持活跃 `QWebEngineView`；切换到其他插件时销毁或挂起当前页，避免 N 个 Chromium 渲染上下文同时驻留。

**早期验证建议**

先按方案二做最小闭环：左侧导航 + 一个 `QWebEngineView` + 一个 Python 侧 `QWebChannel` 桥接对象，HTML 设置页只调用 `get/set`，Python 侧先写本地 JSON，暂不接多语言插件后端，快速验证统一设置壳的交互和资源管理。

**需早期实测的约束**

`QWebEngineView` 捆绑 Chromium，会显著增加安装包体积和冷启动内存。若课堂助手需分发给低配置教室电脑，应早期实测启用 WebEngine 后的安装包大小和空闲内存，再决定是否接受该代价。

---

## 三、MSP 协议调研与选型结论

### 3.1 名称歧义：两个不同的 MSP

在 GitHub 上搜索“MSP”会遇到至少两个不同协议：

| MSP 含义 | 用途 | 与项目相关性 |
|---|---|---|
| **Multiwii Serial Protocol** | 二进制、串行、面向硬件，用于 Betaflight/INAV 等无人机飞控与地面站/传感器通信，依赖物理串口、定长帧头与 XOR/CRC 校验 | **不相关**，解决嵌入式硬件字节流传输，非桌面进程结构化消息交换 |
| **Model Sensing Protocol** | 让同一机器或局域网内进程互相发现、调用彼此工具（Tools）并广播事件，强调“无需中心枢纽” | **高度相关**，正是团队深度使用的协议 |

### 3.2 Model Sensing Protocol 核心设计

**通信原语**

- **工具调用（Tool Call）**：一个节点调用另一个节点注册的“工具”，可映射为启动器调用插件的设置读写、状态查询等操作。
- **信号广播（Signal）**：节点推送事件，订阅该信号的节点收到通知，适合“设置已变更”“状态更新”等事件。
- **节点发现（Discovery）**：节点通过“租约”（lease）宣告存在，其他节点读取声明文件发现可用服务，无需静态配置；启动器可动态发现已加载插件。

**多语言实现现状**

| 实现 | 语言 | 状态 |
|---|---|---|
| `msp-py` | Python 3.10+ | 参考实现，PyPI 预发布版（核对时为 `0.1.0a2`，2026-11-07）；「272 个测试通过」公开无法核验 |
| `msp-ts` | TypeScript / Node ≥ 22.6 | 零依赖，与 `msp-py` 字节级互通，24 个测试通过 |
| `msp-cpp` | C++20 | 仓库尚未公开 |
| `msp-dotnet` | C# / .NET | 仓库尚未公开 |
| `dsh-msp` | JavaScript | 作为 DeepSeek Harness 插件使用，将节点工具暴露给 AI 代理 |

Python 与 TypeScript 参考实现公开且可互操作；C++ 与 C# 官方实现标注为私有，Java 实现未出现。

**协议规范最小可用要求**（修订 `2026-10-10`；2026-11-20 核对后修正）

- **帧格式**：**4 字节大端长度前缀 + UTF-8 JSON**。补充三条硬约束：字段名用 **snake_case**；非 ASCII **按原始 UTF-8 发送，不得转义成 `\uXXXX`**；`payload` **必须是 JSON 对象**（要发数组就塞进一个 key）；一条报文一帧，不得跨帧拆分或合并。
- **握手**：HELLO（携带 manifest）→ ACK（**也回带自己的 manifest**）。⚠️ 这是**双向**能力交换，双方都在拿到对端 manifest 后才认为 peer 可用；握手消息**不得带 `reqid`**；acceptor 收到的第一条不是 `hello` 就必须关闭连接。
- **发现**：读写共享目录声明文件，按 `node_id` 去重。目录默认 `~/.msp/nodes`，文件为 `{node_id}.json`，**原子写**（先写 `.json.tmp` 再 `os.replace`，临时文件名**不得**以 `.json` 结尾）；声明**只含 Endpoint，不含工具清单**——manifest 只在握手时交换。
- **存在性与心跳是两件事**（⚠️ 原稿把两者混为一谈）：
  - 连接级心跳：`heartbeat_interval` **15 s 发 PING**，`heartbeat_timeout` **45 s**。判据是“**没收到任何报文**”，不是“没收到 pong”；心跳只判断**链路**是否还活着，不代表应用健康。
  - 存在级租约：`renew_interval` **10 s 续约**，`stale_after` **30 s** 过期，`poll_interval` **30 s** 兜底扫描。因此**崩溃节点从邻居表消失的上界是 60 s**（30 过期 + 最坏 30 轮询），而不是 45 s。

规范明确设计为“每一层都可扩展”，最小客户端实现工作量可控。

### 3.3 在“团队自研 + 仅 Python/C++ 插件”前提下的结论

由于 MSP 是团队自己人开发的协议，且插件语言仅 Python 和 C++，上一轮基于“协议成熟度不足”的保留意见不再成立。**MSP 应作为项目一等公民，围绕其节点模型设计启动器。**

**核心模型匹配**

MSP 的 **“Everything is a node. Everything is a signal.”** 与插件架构高度契合。启动器和每个插件都可作为独立 MSP 节点，通过工具调用和信号通信，无需另发明插件管理协议。

| MSP 原语 | 启动器中的用途 |
|---|---|
| `@node.tool("name")` | 插件向启动器声明“设置读取”“设置写入”等工具 |
| `node.call(peer, tool, args)` | 启动器或 HTML 桥接层调用插件设置工具 |
| `@node.on(path)` / `node.publish(path, data)` | 插件广播“设置已变更”等事件，启动器订阅后推送 UI |
| 发现（Discovery） | 启动器自动发现已启动插件节点，无需硬编码插件清单 |

### 3.4 推荐架构：启动器 = MSP 节点 + QWebChannel 桥接层

**QWebChannel 负责“HTML ↔ Python”，MSP 负责“Python 启动器 ↔ 各语言插件”，二者分层协作而非互斥。**

```text
┌──────────────────────────────────────────────────┐
│  HTML 设置页 (在 QWebEngineView 中)               │
│    └─ qwebchannel.js → QWebChannel 对象           │
└────────────────────┬─────────────────────────────┘
                     │ QWebChannel (属性 / 槽 / 信号)
┌────────────────────▼─────────────────────────────┐
│  Python 启动器 (MSP 节点 A)                       │
│    └─ MSPNode("launcher")                         │
│         ├─ @node.tool("settings_get")   ← 本地工具 │
│         ├─ @node.tool("settings_set")             │
│         └─ node.call(peer, "plugin_settings_get") │
└────────────────────┬─────────────────────────────┘
                     │ MSP / TCP (JSON + 长度前缀)
        ┌────────────┴────────────┐
        ▼                         ▼
┌───────────────┐         ┌──────────────────────┐
│ Python 插件    │         │ C++ 插件              │
│ (MSP 节点 B)   │         │ (MSP 节点 C)          │
│ msp-py 原生    │         │ 自行实现最小 MSP 客户端 │
└───────────────┘         └──────────────────────┘
```

**关键决策**：启动器在 MSP 网络中不是“网关”或“中转站”，而是**普通 MSP 节点**。HTML 发起的设置请求由启动器以自身节点身份向目标插件发起 `node.call`。插件不需要知道 HTML 和 QWebEngineView 的存在，只响应 MSP 工具调用。这保持 MSP“无中心枢纽”设计哲学，同时让启动器承担天然的用户入口角色。

### 3.5 HTML 设置页桥接：轻量 `SettingsBridge`

Python 侧创建派生自 `QObject` 的桥接对象，只暴露设置操作语义化接口，不暴露 MSP 内部细节。

```python
class SettingsBridge(QObject):
    # 信号：插件设置变更时通知 HTML
    settingChanged = Signal(str, str)  # (plugin_id, changed_key)

    @Slot(str, str, result=str)
    def getSetting(self, plugin_id: str, key: str) -> str:
        # 内部通过 MSPNode.call 调用插件的 "settings_get" 工具
        ...

    @Slot(str, str, str, result=bool)
    def setSetting(self, plugin_id: str, key: str, value_json: str) -> bool:
        # 内部通过 MSPNode.call 调用插件的 "settings_set" 工具
        ...
```

HTML 侧通过 `qwebchannel.js` 拿到 `bridge` 后调用 `bridge.getSetting(pluginId, key)`。启动器内部 `SettingsBridge` 持有 `MSPNode` 引用，将调用翻译为 MSP 的 `node.call(peer, "settings_get", {...})`，再把响应序列化回 JSON 返回 JS。

**设置变更推送**：插件写入设置成功后 `node.publish("notify.settings.changed", {...})` 广播信号；启动器订阅后通过 `SettingsBridge.settingChanged.emit(...)` 触发 QWebChannel 信号，HTML 侧 JS 监听并更新 UI，无需轮询。

⚠️ **信号路径也不能用斜杠**。`path` 的语法是 `segment("."segment)*`，段内只允许 `ALPHA / DIGIT / _ / -`，分层约定为 **domain 在前**（`<domain>.<entity>.<action>`）。斜杠是 **pattern ID** 的命名空间分隔符（`msp/multi-round`），两者**不得混用**。所以写 `notify.settings.changed`，而不是 `plugin/settings/changed`。domain 前置的好处是可以一次订阅 `notify.**` 收下全部现有与将来的通知。另外：`publish` 是广播，**不指定 target**，订阅方本地按 path 过滤；信号是 fire-and-forget，**不保留**，离线期间的事件收不到——需要状态就去 `call` 工具查。

### 3.6 C++ 插件集成：官方库未公开，但最小实现可控

`msp-cpp` 仓库尚未公开，无法直接依赖官方库。但 MSP 规范的最小可用客户端只需四件事：**4 字节大端长度前缀 + UTF-8 JSON 帧、HELLO→ACK 握手、共享目录声明文件发现、15 秒心跳**。对 C++ 插件而言，约几百行的轻量 MSP 客户端即可实现互通，可对照 `msp-py` 与 `msp-ts` 的互通测试用例验证兼容性。

**建议**：推动 `msp-cpp` 仓库转为公开，或至少将最小客户端代码共享给 C++ 插件作者。这是最直接的解决路径。

C++ 插件需暴露与 Python 插件一致的工具：

- `settings_get`：接收 `{key: string}`，返回 `{value: ...}`
- `settings_set`：接收 `{key: string, value: ...}`，返回 `{ok: bool}`
- （可选）`settings_list`：返回支持的所有设置键及元数据（类型、默认值、可选项）

⚠️ **工具名不得带点**。规范把工具名限定为 `[a-z0-9_-]+`（无大写、无点、无斜杠），因此不能写成 `settings.get` 或 `yourplugin.settings.get`，正确形式是 `settings_get` / `myplugin_settings_get`。

⚠️ **也不需要用插件名前缀避重名**。工具表是**节点作用域**的（每个 peer 携带自己的 manifest），`node.call(peer, "settings_get", {...})` 本身就指定了 peer，多个插件各自注册 `settings_get` 不会冲突；前缀只在“同一节点内需要区分来源”时才有意义。MSP 工具调用基于 `reqid`，启动器通过 `node.call(peer, tool, args)` 发起调用，响应与请求按 `reqid` 匹配，工具名**精确匹配、不支持通配符**。

⚠️ **失败的表达方式是字符串，不是错误码**。`tool_result.payload.error` 里放的是异常文本（“error as value”），规范明确不要期待读 `code`；`-32601/-32602/-32603` 参考实现均未发出，只有未知 `type` 回 `-32600`、授权拒绝回 `-32000`。映射成启动器的错误类型是桥接层的职责。

### 3.7 生命周期与发现机制约定

- **推荐模式**：启动器先启动并成为 MSP 节点、开始扫描共享目录；随后启动器通过现有插件加载机制（Python 加载器 + 子进程拉起 C++ 插件）启动各插件。插件启动后写入声明文件，发现层下一轮扫描自动发现。启动器无需在拉起插件后立即等待就绪，发现层异步完成对接。
- **避免模式**：依赖插件先于启动器启动并写入声明文件。共享目录路径应在启动器启动时确定并传递给插件子进程（环境变量或命令行参数），确保双方使用同一目录。
- **连接策略**（⚠️ 原稿说“MSP 连接策略是惰性的”，不准确）：规范默认 `connect_policy = eager`，**发现即拨号**。两种可选玩法：
  - 想“启动瞬间不拨号、第一次调用再连”——显式选 `lazy`（内置 preset 里 `LOCAL_TOOL`、`OBSERVER` 是 lazy；`LOCAL_AI`、`FULL_PEER` 是 eager），或自定义 preset 的 `connect_policy`。lazy 下第一次调用会明显变慢，因为握手发生在这次调用里。
  - 不在意启动多几毫秒就用 `FULL_PEER`，设置页切换时不必再等握手。
  - ⚠️ **preset 不上线**：eager/lazy 是纯本地策略，不写进 manifest。启动器**无法**从 manifest 判断某个插件会不会主动拨自己，别把这类判断写进逻辑。
- **启动时序**（新增，容易踩坑）：`start()` 里目录扫描是同步的，但拨号是异步的；`settle()` 之前 `publish()` 会打到空连接集且**静默丢弃、不报错**。启动器若要广播“设置已加载”这类事件，先 `node.start()`（默认 `settle_timeout = 0.5 s`）或显式 `node.settle()`。
- **消失延迟**（新增）：插件崩溃后最坏 **60 s** 才从邻居表消失（租约 30 s + 轮询 30 s）。插件列表/状态图标必须容忍这个窗口，不能一发现“没连上”就判定插件故障。

### 3.8 MSP 实施步骤

1. **最小闭环（1–2 天）**：引入 `msp-py`，创建 `MSPNode`；让一个 Python 插件设置页 HTML 通过 `SettingsBridge` 完成 `getSetting`/`setSetting` 往返，验证 QWebChannel ↔ MSP 桥接语义。
2. **Python 插件全量接入**：定义统一设置工具契约（`settings_get` / `settings_set` / `settings_list`），启动器侧抽象 `PluginSettingsClient` 封装 MSP 调用细节，`SettingsBridge` 只依赖该客户端。未来 C++ 插件接入时启动器侧零改动。
3. **C++ 插件接入**：与 C++ 插件作者对齐最小 MSP 客户端实现，共用帧格式和握手测试向量验证互通性。`PluginSettingsClient` 不区分对端语言，只关心工具调用语义。
4. **信号化扩展**：当插件需向设置页推送实时状态（如“设备已连接”“配置已重新加载”），使用 `node.publish`/`node.on`，启动器订阅后经 QWebChannel 信号推送到 HTML。按实际需求推进，初期不过度设计。

**需向团队确认的外部依赖**：`msp-cpp` 仓库公开时间线，或 C++ 插件作者是否已有可用最小客户端。若均无，第三步工期取决于 C++ 侧实现最小 MSP 客户端的投入，而非启动器侧工作量；启动器架构在第一步完成后已定型。

### 3.9 版本与生态现状（2026-11-20 核对）

> 本节是上述结论的时效性附件。MSP 项目在 2026-10-29 至 11-07 之间有明显推进，此前基于旧资料的判断按本节更新。

**规范与实现的时间差**

| 项 | 规范 / 文档站 | PyPI `msp-py` |
|---|---|---|
| 撰写本稿时 | 协议修订 `2026-10-10`（Draft） | `0.1.0a1` |
| 本次核对时 | 修订**仍是** `2026-10-10`，规范正文一字未改 | **`0.1.0a2`**（2026-11-07 上传） |
| 不一致处 | 正文仍写 `0.1.0a1`、272 测试 | 包 README 已明显超出文档站 |

结论：**协议的行为契约稳定**（不用担心规范漂移），但**包的 API 表面在扩张、且文档站落后于包**。以包 README 为准，遇到对不上的地方再回查规范。

**`0.1.0a2` 新增、而规范与文档站都没有的能力**

- **`msp/a2a` 模式**：把 A2A v1.0 的对象模型与 11 个操作直接映射成 MSP 信号，复用既有传输/发现/授权表，不走 HTTP、不走 JSON-RPC。规范目前仍只把 A2A 折算成 `msp/task`，两者口径不同。
- **`Manifest.skills` / `SkillDescriptor`**：把“能做什么（tool）”与“该怎么用（skill）”拆开，`whenToUse` 供调用方判断值不值得取全文，`lint_skills()` 机检 skill 引用的工具是否真实存在。
- **`Peer` 视图与 `peer.t`**：`peer.t.get_weather(...)` 直接得到 `ToolResult`，`.unwrap()` 抛异常；`peer.t.signature()` / `describe()` / `conflicts()` 可用于自动生成设置页或调试面板。
- 对启动器的**实际用法**：`peer.t` 的签名与文档可用来驱动“设置项元数据”；`skills` 那种“把流程性说明挂在清单里”的思路也可借用。但**不要**把这些写进启动器与插件之间的最小契约——它们不属于规范，跨语言对端（C++）不会有。

**仓库与可验证性**

- 规范正文已**公开**：`msp-site` 仓库的 `docs-site/spec/`（14 篇），线上对应 `/docs/spec/`。
- 参考实现的 `Repository / Homepage / Issues` 指向 **`git.tsinghua.edu.cn/modelsensingprotocol/modelsensingprotocol`**（需登录，非公开）；GitHub 的 `hxh230802/MSP` 仍私有。
- 后果：**规范可读、实现不可读**。C++ 侧要写最小客户端只能照规范、不能照 Python 源码；“272 个测试通过”之类的数字公开无法核验。
- 运行期依赖：`msp-py 0.1.0a2` 依赖 **`watchdog >= 4.0, < 7`**（目录事件通道），打进启动器时要计入体积。

**已有的真实落地案例**

`NotchPeninsula`（Windows 灵动岛挂件，C# / .NET 10，Apache-2.0）把自己注册成 `notchpeninsula` 节点，只暴露 `media_status` / `media_control` / `notify` 三个小工具。它的价值在于证明**“已经在跑、有窗口的程序”只需薄薄一层就能成为节点**——正是课堂助手插件的处境，比任何 demo 都接近本项目形态。官方给出的取舍也直接可用：只暴露邻居有正当理由触碰的那部分（它刻意不提供 `open_settings`、不做任意 UI 自动化）。

**对最小契约的最终建议**

| 项 | 结论 |
|---|---|
| 工具名 | `settings_get` / `settings_set` / `settings_list`（`[a-z0-9_-]+`，无点、无大写） |
| 工具参数 | `settings_get {key}` → `{value}`；`settings_set {key, value}` → `{ok}`；`settings_list` → 键与元数据 |
| 失败表达 | `payload.error` 是**字符串**，没有 `code`；桥接层自行映射成 UI 错误类型 |
| 节点身份 | 每个插件一个 `node_id`（`[a-z0-9_-]+`、**必须全小写**；同节点对撞时字典序小者负责拨号） |
| 启动器 preset | `FULL_PEER`（discovery + presence + eager）或自定义；插件侧建议 `LOCAL_TOOL`（lazy，只应答不主动拨号） |
| 启动时序 | `start()` 后先 `settle()` 再 `publish`，否则广播打到空连接集且**不报错** |
| 消失容忍 | 插件崩溃后最坏 **60 s** 才从邻居表消失，UI 不能立刻判死 |
| 版本预期 | 规范 `2026-10-10` 可视为稳定；包按 `0.1.0aN` 快速迭代，接入时**锁版本** |

---

## 四、PCL 启动器开源情况

### 4.1 官方版 PCL：源码公开，但非标准开源

官方 PCL（开发者“龙腾猫跃”）源代码托管在 GitHub（如 `Meloong-Git/PCL` 等仓库），说明中提到“为支持社区研究而公开”，包含 UI 库、动画、下载、Minecraft 启动等大部分模块。

但其许可证为自定义 **《PCL 分发有限许可》**（PCL Distribution Limited License），并非 OSI 认可的标准开源协议。核心特点：

- **权利保留**：除许可证明确授予的权利外，开发者保留软件及相关知识产权全部权利。
- **允许有限分发**：后续更新允许分发衍生作品，但需满足协议要求（如名称以 Plain Craft Launcher 开头并注明第三方修改）。
- **非永久性保证**：无附加许可时，开发者无法对允许性表述作出永久性保证。

因此官方 PCL 更准确为 **“源代码公开”（Source-Available）**，不完全等同于 MIT/GPL 等标准开源软件。

### 4.2 社区版：更接近标准开源

- **PCL2-CE**（社区版）：被描述为“完全免费、开源”，C# 编写并遵循开源协议，但与官方版数据不互通，且与官方开发者无关。
- **PCL.Neo**（新一代重构版）：核心库 `PCL.Neo.Core` 明确使用 **MIT 许可证**，主项目沿用与主线相同协议。

### 4.3 对课堂助手项目的含义

- **官方 PCL**：主要价值在于**架构和实现思路参考**。直接复用代码需仔细阅读《PCL 分发有限许可》具体条款，确认使用场景（尤其分发方式）是否符合要求。
- **社区版（如 PCL.Neo 的 MIT 许可部分）**：若仅需某个独立模块（如 UI 核心库），MIT 许可约束更少，可能是更稳妥选择。

---

## 五、用 Python 复刻 PCL 界面、UI 与动画

### 5.1 定位与边界

PCL2 基于 WPF 和 VB/.NET 构建，与 Python 生态无直接代码复用路径。复刻核心工作是将 PCL2 设计拆解为**布局结构、控件行为、动画节奏**三个层面，在 Python UI 框架中重新实现。**参考设计语言，而非移植代码。**

### 5.2 技术选型：PySide6 + QML

**推荐 PySide6 + QML**，理由：

- **PySide6**：LGPL 授权，商用无额外负担，控件库丰富，Qt 官方 Python 绑定。
- **QML 动画能力**：声明式 UI 语言，内置 `NumberAnimation`、`Behavior`、`State` 切换等动画原语，可精细控制属性过渡曲线和时长，与 PCL2“动画模块驱动视觉过渡”思路高度契合。
- **可借鉴组件库**：社区已有 **FluentQML** 等基于 PySide6 + QML 的组件库，声称提供 120fps+ 动画体验，可作为复刻起点，减少从零搭建动画基础的工作量。

**不推荐**：`Tkinter`、`customtkinter` 动画能力有限，难以还原流畅感。`PyWebview` + HTML/CSS 也可行，但若设置页已计划用 QWebEngineView 嵌入 HTML，再为启动器主界面维护一套 Web 技术栈会造成技术分裂。

### 5.3 设计拆解与 QML 映射

**布局骨架：左侧导航 + 右侧内容分页栈**

PCL2 采用左侧面板导航、右侧面板显示内容的经典结构，页面类型包括启动、下载、联机、设置等，通过页面栈支持前进/返回。QML 映射：

- 左侧导航栏：`Column` 或 `ListView` 放置导航按钮。
- 右侧内容区：`StackView` 管理页面切换，原生支持 push/pop 过渡动画，定义 `transition` 方向与曲线即可获得连贯页面切换感。

**核心控件 QML 对应物**

| PCL2 控件/行为 | QML 实现思路 |
|---|---|
| **通知系统（Hint）**：左下角弹出，按文本长度决定停留时间，支持信息/成功/错误，重复通知重置计时而非新建 | 左下角用 `Column` 堆叠通知项；每项用 `SequentialAnimation` 控制“从左滑入 → 停留 → 滑出”，停留时长绑定文本长度；维护 `ListModel` 处理去重和重置。 |
| **对话框系统**：文本、输入、选择、登录四种类型，居中显示，队列管理 | `Popup` 或自定义 `Overlay` 居中呈现；队列用 `ListModel` + `Timer` 串行处理，避免多个对话框同时弹出。 |
| **自定义图片控件（MyImage）**：本地/远程加载、缓存、WebP、失败回退 | QML `Image` 原生支持网络 URL 和缓存；WebP 支持取决于 Qt 图片插件，可能需额外引入 `qtimageformats`；回退源用 `onStatusChanged` 切换 `source` 实现。 |
| **窗口管理**：自定义标题栏、拖拽、缩放、过渡动画 | 无边框窗口（`Qt.FramelessWindowHint`）+ 自定义标题栏 `Rectangle`；拖拽通过 `MouseArea` 修改窗口位置；缩放需自行实现边缘拖拽逻辑（QML 或 Python 侧配合）。 |

**动画节奏：从“能跑”到“有质感”**

PCL2 动画核心在于状态变化的连贯性，动画引擎将计算与 UI 线程解耦以避免卡顿。QML 中无需复刻其“生产者-消费者通道架构”，但应遵循同样原则：**用声明式 `Behavior` 和 `Transition` 管理状态变化，而非命令式手动插值。**

- 按钮悬停/按下反馈：`ColorAnimation` + `ScaleAnimator`，绑定 `MouseArea` 的 `containsMouse` 和 `pressed`，设置 `Behavior on color { ColorAnimation { duration: 120 } }`。
- 页面切换过渡：`StackView` 的 `pushTransition`/`popTransition` 中定义 `NumberAnimation`，控制透明度或水平位移，时长 200–300ms，曲线用 `Easing.OutCubic` 或 `Easing.InOutQuad`。
- 通知滑入滑出：`SequentialAnimation` 串联 `x` 属性 `NumberAnimation`，滑入用 `OutCubic`、滑出用 `InCubic`，形成“快进慢出”自然感。

**务实起点**：先用 FluentQML 或 Qt Quick Controls 2 默认样式搭布局骨架，再把 PCL2 中辨识度最高的两三个动画（通知弹出、页面切换、按钮反馈）用 QML 动画重写，即可获得接近质感。

### 5.4 法律与许可证边界

PCL2 源代码公开，但《PCL 分发有限许可》并非标准开源协议。其中一条对复刻界面有直接影响：**“界面的主要色相必须为蓝色（即使没有修改功能）”**。

- 可以参考其**布局结构、交互逻辑和动画节奏**，这些属于设计思路层面，通常不受著作权保护。
- 不应直接复制源代码，也不应使衍生作品在视觉识别上与原版 PCL2 产生混淆（如同名、同图标、同蓝色主色调组合）。
- 若对外分发（尤其商业分发），更稳妥做法：借鉴“分页导航 + 通知系统 + 流畅过渡”的设计范式，但在配色、图标、控件细节上建立自己的视觉语言。UI 布局著作权保护通常较弱，但具体图形素材、图标和独特视觉表达仍可能构成侵权风险。

### 5.5 复刻路线

1. **第一阶段（1–2 周）：骨架与导航**。PySide6 + QML 搭建无边框窗口、自定义标题栏、左侧导航栏和 `StackView` 页面栈。目标：空白页面间流畅切换，过渡节奏接近 PCL2 观感。
2. **第二阶段（2–3 周）：核心控件**。实现通知系统（Hint）、对话框队列、自定义按钮悬停/按下动画。这三个是 PCL2 界面“手感”主要来源，优先完成可让复刻品立刻具备辨识度。
3. **第三阶段（持续迭代）**：逐页填充内容。将课堂助手实际功能页面（插件设置、课堂工具等）套入 QML 骨架，根据使用反馈微调动画时长和缓动曲线。

**捷径**：从 PCL2 公开源代码中**阅读 UI 库和动画模块的组织方式**（而非复制代码），理解其如何将“通知队列”“对话框队列”“页面栈”抽象为独立模块，再在 QML 中用对应模型-视图结构重新实现，比对着截图凭空猜测高效得多。

---

## 六、总体实施路线汇总

| 阶段 | 任务 | 产出/验证点 |
|---|---|---|
| 1. 设置壳最小闭环 | PySide6 + QML 无边框窗口、左侧导航、`StackView`；一个 `QWebEngineView` + `QWebChannel` 桥接；HTML 调用 `get/set`，Python 写本地 JSON | 验证统一设置壳交互与 WebEngine 资源管理 |
| 2. 引入 MSP | 启动器创建 `MSPNode`，Python 插件注册 `settings_get` / `settings_set` / `settings_list` 工具；`SettingsBridge` → `PluginSettingsClient` → MSP 调用 | 验证 QWebChannel ↔ MSP 桥接语义 |
| 3. C++ 插件接入 | C++ 侧实现最小 MSP 客户端（帧、握手、发现、心跳）；启动器侧零改动 | 验证跨语言工具调用互通 |
| 4. 信号化推送 | 插件 `publish` 设置变更事件，启动器订阅并经 QWebChannel 信号推 HTML | 消除轮询，实时更新 UI |
| 5. PCL 风格 UI 复刻 | 通知系统、对话框队列、按钮反馈、页面过渡动画 | 形成课堂助手自有视觉语言，规避许可证风险 |
| 6. 分发前实测 | 安装包体积、空闲内存、低配教室电脑冷启动 | 决定 WebEngine 方案是否可接受 |

**关键依赖确认项**

- `msp-cpp` 仓库公开时间线，或 C++ 插件作者是否已有最小 MSP 客户端实现。
- `msp-py` 的版本锁定策略：规范 `2026-10-10` 稳定，但包按 `0.1.0aN` 快速迭代（核对时为 `0.1.0a2`），接入时**锁版本**并记录对应 revision。
- 课堂助手目标运行环境的最低配置，用于评估 QWebEngineView 捆绑 Chromium 的代价。
- 对外分发前完成 PCL 设计参考的许可证合规审查，确保未复制受保护素材与独特视觉表达。

---

## 七、结论摘要

1. **插件设置页**：采用“统一设置壳（左侧导航 + HTML 标签页）+ 插件后端自治”的混合架构，启动器只做壳与通信代理，避免成为业务逻辑瓶颈。
2. **MSP 协议**：作为团队自研且插件语言仅 Python/C++，应作为一等公民深度使用；启动器作为普通 MSP 节点，通过 `SettingsBridge` 桥接 QWebChannel 与 MSP 工具调用；C++ 侧需自行实现最小 MSP 客户端或推动官方 `msp-cpp` 公开。实现时遵守三条已核校的约束：工具名只能是 `[a-z0-9_-]+`（`settings_get`，不是 `settings.get`）；连接默认 **eager**，lazy 需显式选；崩溃节点消失上界 **60 s**（心跳 45 s 只管链路）。规范修订 `2026-10-10` 稳定，`msp-py` 仍 `0.1.0aN` 快迭代，接入锁版本。
3. **PCL 开源**：官方版源码公开但非标准开源，社区版部分模块（如 PCL.Neo.Core 的 MIT 许可）更宽松；复刻应参考设计而非复制代码，注意蓝色主色相等许可证约束。
4. **PCL 界面复刻**：推荐 PySide6 + QML，按“骨架 → 核心控件 → 逐页填充”三阶段推进，优先复刻通知系统、对话框队列和按钮/页面过渡动画。