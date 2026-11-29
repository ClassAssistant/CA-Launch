# ClassSoftwareHub 可借鉴点

> 分析对象：<https://github.com/c1201y/ClassSoftwareHub>（2026-11-22 核对，`main` 分支）
> 用途：整理这个项目里**能落到课堂助手启动器上**的做法，附具体代码/数据示例与落地顺序。
> 本文只借鉴**数据结构与工程思路**；该项目是 GPL-3.0，代码级复用见 §5。

---

## 0. 一句话结论

它是一个**内容型站点**（138 个软件条目的目录站），我们用不上它的界面，但有三个东西可以直接搬：
**条目数据模型**、**现成的课堂软件清单**、**"注册表 + 自动路由"的扩展方式**。
其余工程实践（自动更新、体检报告、容错、单文件打包）属于"值得知道、按需再抄"。

---

## 1. 项目速览

| 项 | 值 |
|---|---|
| 定位 | 面向电教委员 / 班级电脑的常用软件下载站 |
| 技术栈 | Vue 3.5 + Vite 8 + TypeScript 6 + vue-router 4（hash 路由），纯静态无后端 |
| UI | WinUIonWeb（第三方 WinUI 风格 Vue 组件库） |
| 许可 | GPL-3.0-only |
| 规模 | `软件数据/apps/*.json` 139 个文件（138 个软件 + 1 个模板）、21 个内置工具、8 个页面路由 |
| 版本 | v2.3.5「Tangram」 |
| 部署 | GitHub Pages / Cloudflare Pages；另可 `SINGLEFILE=1` 打成约 2 MB 单文件 HTML 离线运行 |
| 热度 | 20 star / 1 fork / 14 open issue，单人维护（c1201y / Tiny-Nick） |

**功能面**：软件下载（分类、详情、系统限制、版本、体积、校验值、直链）、全站搜索（Ctrl+K）、
AI 导航、内置工具集、回声洞、投稿、反馈中心、桌面版下载、条款页。

---

## 2. 三条直接价值（详解）

### 2.1 软件条目的数据模型

#### 它是什么

它不是把软件信息写死在页面里，而是**一个软件一个 JSON 文件**，页面只负责渲染。

`软件数据/apps/7-zip.json`（节选，字段真实）：

```json
{
  "id": "7-zip",
  "name": "7-Zip",
  "icon": "https://.../7zip.png",
  "category": "system",
  "tagline": "开源免费、压缩率高、无广告的解压软件",
  "description": "7-Zip 是一款开源免费的文件压缩 / 解压软件……",
  "version": "26.06",
  "size": "1.6 MB",
  "system": "Windows XP ~ 11、Linux x64 / x86 / ARM64",
  "platforms": ["windows", "linux"],
  "website": "https://www.7-zip.org/",
  "github": "https://github.com/ip7z/7zip",
  "author": "ip7z",
  "license": "LGPL-2.1",
  "downloads": [
    { "platform": "Windows 64位 安装版", "note": "64位系统推荐", "size": "1.6 MB",
      "url": "https://www.7-zip.org/a/7z2605-x64.exe" },
    { "platform": "Linux x64", "url": "https://github.com/ip7z/7zip/releases/download/26.06/7z2606-linux-x64.tar.xz",
      "size": "1.5 MB" }
  ],
  "sort": 47
}
```

对应的类型定义在 `src/gallery/data/index.ts`（629 行），字段分三组：

| 组 | 字段 | 为什么要分出来 |
|---|---|---|
| 身份 | `id` `name` `icon` `category` | `id` 同时是路由：`#/download/7-zip`；`category` 必须是 `categories.json` 里的 key |
| 展示文案 | `tagline` `description` `notice` `version` `size` `system` | 首页卡片只用 `tagline`，详情页才用 `description`，避免首页加载全文 |
| 机器可读 | `platforms[]` `downloads[]` `sort` `license` `website` `github` | `platforms` 喂给筛选器，`downloads` 喂给下载按钮，`sort` 控制顺序 |

#### 三个细节值得特别学

1. **`system` 与 `platforms` 分开**
   `system` 是给人看的原文（"Windows XP ~ 11、Linux x64 / x86 / ARM64"），
   `platforms` 是给机器筛的 key 数组（`["windows","linux"]`）。
   只用 `system` 做筛选得解析自然语言；只用 `platforms` 又丢失版本细节。两个都存，各司其职。

2. **校验值只存裸十六进制，算法按长度认**
   `hash` 字段只写纯 hex，页面按长度判定算法：32=MD5、40=SHA-1、56=SHA-224、64=SHA-256、96=SHA-384、128=SHA-512。
   好处：不用额外存 `hashAlgo` 字段，也不会出现"字段写 SHA-256、实际值是 MD5"的自相矛盾。

3. **数据坏了不能拖垮整站**
   loader 逐个文件解析，单个 JSON 语法错误就跳过它、其余照常渲染，并在页面顶部显示一条红条：
   "几个文件失败 + 文件名 + 大致行号 + 原因"。
   这条规则让"改数据"变成低风险操作——这也是它敢把 138 个文件交给外部投稿流程兜底的原因。

#### 我们能怎么用

我们现在「插件市场」的卡片是**写死在 QML 里的**：

```qml
// PluginPage.qml 现状
model: [
    { name: "白板协作", author: "课堂组", tag: "课堂", desc: "多人在线白板，支持笔迹与图片" },
    ...
]
```

照它的拆分方式，可以收敛成两组文件：

```
launcher/data/
├─ plugins/<id>.json      一个插件一个文件（镜像 ClassSoftwareHub 的 apps/）
└─ categories.json        插件分类（课堂 / 工具 / 系统 …）
```

单个插件 JSON 草案（字段按我们的场景裁剪）：

```json
{
  "id": "whiteboard",
  "name": "白板协作",
  "icon": "assets/plugins/whiteboard.webp",
  "category": "classroom",
  "tagline": "多人在线白板，支持笔迹与图片",
  "version": "1.2.0",
  "size": "3.4 MB",
  "author": "课堂组",
  "license": "MIT",
  "runtime": ["python"],
  "msp": { "node_id": "whiteboard", "tools": ["board_open", "board_clear"] },
  "updated": "2026-11-18",
  "sort": 10
}
```

注意最后两条是**我们特有**的：`runtime`（插件是 Python 还是 C++，决定用哪个加载器）
和 `msp`（它的节点 id 与声明的工具，正好对上启动器作为 MSP 节点要做的事）。
这两条 ClassSoftwareHub 没有，因为它是"下载站"，我们是"运行器"。

---

### 2.2 现成的课堂软件清单

#### 它是什么

`软件数据/apps/` 里的 138 条，全是电教委员真实会装在班级电脑上的东西：
希沃系列（白板 / 课堂助手 / 视频展台 / 品课）、ClassIsland、班级优化大师、WPS 教育考试专用版、
7-Zip、Bandizip、NanaZip、SpaceSniffer、Geek Uninstaller、火绒、微信、QQ、腾讯会议、
Chrome / Firefox、VLC、PotPlayer、Python、.NET 运行库合集、BongoCat、UU 远程、RAMMap……

分类是 6 类（`软件数据/categories.json`）：

| key | 名称 | 典型内容 |
|---|---|---|
| `classroom` | 教学课堂 | 希沃白板、ClassIsland、班级优化大师 |
| `office` | 办公通讯 | WPS、微信、QQ、腾讯会议 |
| `system` | 系统工具 | 7-Zip、NanaZip、SpaceSniffer、Geek Uninstaller |
| `media` | 影音图像 | VLC、PotPlayer、BongoCat |
| `network` | 网络工具 | 浏览器、UU 远程 |
| `utility` | 其他工具 | 运行库、Python、小工具 |

每条都带 `platforms`、`version`、`size`、`license`、`website`/`github` 和**直链 + 校验值**。

#### 它能为我们做什么

1. **当插件市场的真实 mock 数据**：比现在 4 张手写卡片真实得多，而且字段和 §2.1 的模型一致，将来接真数据源不用改结构。
2. **当"装机清单"**：启动器可以据此判断"这台教室电脑还缺什么"（比如缺希沃、缺解压软件），
   这正好是首页那个「一键启动」可以顺带做的事——不是启动我们自己，而是**检查运行环境**。
3. **当离线包/预装包的来源**：它的 `downloads[].url` 多数是厂商直链，能直接用来做"批量预装"。

#### 需要注意

- 清单是**别人的整理结果**，会随上游变更（它自己的 CHANGELOG 里就有"微信安装包长期停在旧版"这种修复记录）。
  我们若引用，必须自己存一份快照并记录抓取时间，不能实时依赖对方仓库。
- 数据里有商业软件（WPS、火绒等）和专有许可，`license` 字段要保留并在 UI 上显示，别默认全部免费。

---

### 2.3 注册表 + 自动路由 的扩展方式

#### 它是什么

它以"内置工具"为例，把**加一个功能**压缩成**加一条数组元素**：

```ts
// src/gallery/tools/index.ts
export const TOOLS: ToolDef[] = [
  {
    id: 'dict',                                  // 路由段：/tools/dict  ← 由它自动生成
    nameKey: 'tool.dict.name',                   // 文案 key，不写死中文
    descKey: 'tool.dict.desc',
    icon: '\uE82D',                              // 图标（字体码位）
    groupKey: 'tool.group.classroom',            // 分组
    load: () => import('./DictTool.vue')         // 懒加载组件
  },
  /* …共 21 条… */
];
```

路由是**算出来的**，不是手写的：

```ts
// src/gallery/router.ts
...TOOLS.map((tool) => ({
  path: `/tools/${tool.id}`,
  name: `tool-${tool.id}`,
  component: tool.load          // 懒加载：不进首屏包
})),
```

分组也是算出来的：

```ts
export function toolGroups() {
  const groups = [];
  for (const tool of TOOLS) { /* 按 groupKey 归并，保持声明顺序 */ }
  return groups;
}
```

#### 为什么这个模式值得抄

| 好处 | 具体表现 |
|---|---|
| 加功能只改一处 | 新工具 = 数组里加一条 + 一个 `.vue` 文件，**路由、侧栏、图标、搜索索引全部自动跟上** |
| 首屏不变大 | `load: () => import(...)` 懒加载，21 个工具不拖慢首页 |
| 文案可翻译 | 注册表里存 `nameKey` 而不是"离线词典"，中文在 `文字设置.ts`、英文在 `Resources.ts` |
| 顺序可读 | 分组顺序 = 数组顺序，不依赖文件名或额外配置 |
| 类型安全 | `ToolDef` 接口把字段钉死，漏字段编译期就报错 |

#### 移植到我们这个启动器

QML 没有"按字符串动态 import 组件"的能力，但等价结构完全可行：

```qml
// qml/Launcher/PluginRegistry.qml  （pragma Singleton）
pragma Singleton
import QtQuick

QtObject {
    readonly property var plugins: [
        { id: "dict",     name: "离线词典", group: "课堂", icon: "book",
          page: "tools/DictToolPage.qml" },
        { id: "timer",    name: "课堂计时", group: "课堂", icon: "clock",
          page: "tools/TimerToolPage.qml" }
    ]

    function grouped() {
        var out = []
        for (var i = 0; i < plugins.length; ++i) {
            var g = null
            for (var j = 0; j < out.length; ++j)
                if (out[j].key === plugins[i].group) g = out[j]
            if (!g) { g = { key: plugins[i].group, items: [] }; out.push(g) }
            g.items.push(plugins[i])
        }
        return out
    }
}
```

页面侧只做两件事：

```qml
Repeater {
    model: PluginRegistry.grouped()
    delegate: Column {
        Repeater {
            model: modelData.items
            delegate: Loader { source: modelData.page }   // 等价于懒加载
        }
    }
}
```

这样"加一个工具页"同样退化成"数组里加一行 + 一个 qml 文件"。

---

## 3. 其他值得借鉴的工程实践

### 3.1 数据与代码分离

- 文案全部收敛到一个 `文字设置.ts`（中文）+ `Resources.ts`（英文），**改字只改值、不动 key**。
- 数据只改 `软件数据/apps/*.json`，**不许改 loader**。
- 好处：数据改动天然低风险，也让"谁能改什么"有明确边界。

> 对我们：`Theme.qml` 已经在扮演"配色/节奏的唯一来源"，可以再进一步，把**所有中文文案**也收进一个 `Strings.qml`。

### 3.2 容错优先

- 单个 JSON 坏了不影响全站（§2.1）。
- 图标挂了不留白洞：优先本地小图 → 远程 URL → 首字母色块，三级回退。
- 外部接口挂了不会卡死：多个 endpoint 依次尝试，把**成功的那个记进 localStorage**，下次直接用。

> 对我们：插件加载失败→弹窗重试/跳过，其实已经是同一思路；可以再补"记住上次可用的节点/端口"。

### 3.3 图标策略（很具体，可直接抄）

- 远程图标一律补一张 **64×64 本地 WebP，文件名 = 条目 id**；
- 文件**必须 ≤ 4096 字节**（Vite 内联阈值），超过就变成额外请求；
- 必须**正方形**（卡片用 `object-fit: cover` 居中裁切）；
- 横版 logo（图形 + 文字的 lockup）**不能整张塞进方框**，要裁出前面的图形部分，否则缩到 64px 糊成一团。

> 对我们：`assets/` 里的插件图标应该同样是"N 个条目 → N 个 64px 小图"，命名跟 `id` 对齐。

### 3.4 自动更新检查（按需再抄）

两条腿：
1. **有 GitHub 仓库的**：读 GitHub Releases 的最新 tag 与 asset，比对版本、体积、直链；
2. **没有仓库的**：按厂商产品码 / winget 清单 / 页面探测解析直链与版本（覆盖微信、QQ、WPS、Chrome、火绒、希沃等 21 款）。

两条硬规则值得抄：
- **版本只许前进**——上游更旧就整项跳过，"把用户带回旧版"比"不更新"更糟；
- **不读安装包正文**——只在响应是 HTML/文本/JSON 时才读，避免为了取文件名下载几百兆。

安全规则也值得抄：**一个条目的版本和直链是一个整体**，任一处解决不了就整条跳过，
否则会出现"版本 26.03、链接还指着 26.02 的文件"。

> 对我们：插件版本检查可以照这个来——`version` 与 `download_url` 绑定判定，宁可不动。

### 3.5 体检报告式运维

它每周五跑一次检查，把结果分成两类：
- **能自证的**（版本、体积、直链可验证）→ 自动写回并部署；
- **不能自证的** → 开一个固定骨架的 Issue：结论 → 待人工处理 → 本次已自动修复 → 不纳入自动跟踪 → 账目。

最后一条"账目"很关键：四个互斥桶的**和必须等于目录总数**，不平就报警。
没有这个约束，报告会同时出现"所有链接都自动更新"和"38 个没人管"这种自相矛盾。

> 对我们：以后插件多了，"哪些能自动跟、哪些只能人工看"也该有个清单，不然没人知道覆盖率。

### 3.6 发布形态：单文件 HTML

`SINGLEFILE=1` 时用 `vite-plugin-singlefile` 把所有 JS/CSS/图标内联成一个约 2 MB 的 `index.html`，
双击即可离线运行。适合发给没有网络的教室电脑。

> 对我们：PySide6 应用也可以做"免安装绿色版"（PyInstaller onedir + 本地资源目录），思路一致。

### 3.7 安全与合规细节

- 严格的 CSP（连内联脚本都按 sha256 白名单放行）；
- 投稿里的联系方式**在浏览器本地用 age 公钥加密**再提交，公开记录里只有密文；
- 下载走"限时签名票据"，加速下载走自建节点；
- 公开仓库规则：**任何文件不得出现凭据**，一旦提交进历史就收不回来。

---

## 4. 我们暂时不需要的部分

| 它有的 | 为什么我们不用 |
|---|---|
| WinUIonWeb 组件库（112 个组件） | 我们是 QML，视觉体系已经自建 |
| 回声洞 / 欢迎弹窗 / 百度统计 | 与启动器职责无关 |
| Cloudflare Worker + OSS 投稿链路 | 我们不是站点，没有 UGC |
| hash 路由 + SEO/OG/JSON-LD | 桌面应用没有爬虫 |

---

## 5. 许可与风险

- **GPL-3.0-only**：如果**拷贝它的代码**（`.ts` / `.vue`）进我们的工程，我们的工程在分发时也需要 GPL-3.0。
  启动器目前没有许可证声明，这一点必须先决定。
- **可以安全借用的**：数据结构与字段约定、目录组织方式、脚本的行为约定（这些是"做法"，不是"表达"）。
- **不能借用的**：它的图标（`src/assets/icons/*.webp` 多数来自各厂商 CDN，版权归厂商）、
  文案原文（`description` 是作者写的）、`SEGOEICONS.TTF` 子集字体。
- 引用它的**软件清单**时，只取"有哪些软件、官网/仓库地址、许可"这类事实信息，描述文字要自己写。

---

## 6. 落地建议（分三步）

| 步骤 | 做什么 | 产物 | 风险 |
|---|---|---|---|
| 1 | 把插件市场的 4 张手写卡片换成 `data/plugins/*.json`，加一个容错的 loader | `data/` 目录 + `PluginStore.qml` | 低，纯数据化 |
| 2 | 把"工具/页面"改成注册表驱动（`PluginRegistry.qml` + `Loader`） | 注册表 + 自动分组渲染 | 低，结构改动 |
| 3 | 用它的 138 条清单做一份**我们自己的**课堂软件快照（只取事实字段，自己写描述） | `data/catalog/*.json` + 抓取脚本 | 中，需处理许可与时效 |

每一步都能独立回退，不牵动窗口/动效那套 UI 代码。

---

## 附：本次分析留在本地的材料

`_ref/csh/` 下有直接抓下来的原文（README、package.json、router、tools 注册表、数据模型、
AGENTS.md、CHANGELOG、样例 `7-zip.json`、`categories.json`），需要复核某个细节时看这里。
