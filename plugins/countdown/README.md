# 倒计时（课堂助手插件）

无边框悬浮小窗，显示「距离 XXXX 年高考还有 N 天」这类倒计时。
**内容不限高考**：中考、期末考、春节、国庆、生日……只要是某个日期都能倒计时，
显示的两行文字也都由你决定。

| 考试类 | 日期类 |
|---|---|
| ![高考](../../docs/screenshots/plugin-countdown.png) | ![国庆](../../docs/screenshots/plugin-countdown-festival.png) |

## 两种模式

| 模式 | 适用 | 行为 |
|---|---|---|
| `exam`（考试） | 高考、中考、期末考… | 显示年份；**每年 8 月 1 日自动把年份 +1**（当天只推一次） |
| `date`（日期） | 春节、国庆、纪念日… | 可开「每年重复」：日期过了自动算下一年；关掉就固定在那个日期 |

天数一律按**日期差**计算（不含时刻），所以一天之内数值稳定。

## 文字自定义

两行文字都是模板，占位符写法与 **Python 的 `str.format` 相同**：

| 占位符 | 含义 | 示例 |
|---|---|---|
| `{name}` | 事件名称 | 高考 |
| `{year}` | 目标年份 | 2027 |
| `{month}` / `{day}` | 目标月 / 日 | 6 / 7 |
| `{days}` | 剩余天数 | 189 |
| `{date}` | 目标日期 | 2027-06-07 |

例子：

```
第一行  距离{year}年{name}还有        第二行  {days}天
第一行  {name} · {year}/{month}/{day}  第二行  还剩 {days} 天
第一行  还有{days}天就是{name}了        第二行  {date}
```

- `{{` `}}` 是转义，会原样显示成一个花括号；
- 写了不认识的占位符（比如 `{foo}`）**不会报错**，原样显示；
- 文字太长时窗口会**自动缩小字号**，不会顶出边界。

## 目录结构

```
countdown/
├─ plugin.json          清单
├─ countdown.py         入口（可独立运行）
├─ config.json          配置（首次保存设置后生成）
├─ icon.svg
└─ settings/
   ├─ index.html        设置页（HTML 形式）
   ├─ style.css
   └─ app.js
```

## 配置

```json
{
  "name": "高考",
  "mode": "exam",
  "year": 2027,
  "month": 6,
  "day": 7,
  "repeat": true,
  "title": "距离{year}年{name}还有",
  "unit": "{days}天",
  "opacity": 0.7,
  "last_modified": ""
}
```

| 字段 | 说明 |
|---|---|
| `name` | 事件名称（≤20 字），对应 `{name}` |
| `mode` | `exam` 或 `date` |
| `year` / `month` / `day` | 目标日期；`exam` 模式下 `year` 是考试年，`date` 模式下是起始年 |
| `repeat` | 仅 `date` 模式：日期过了是否顺延到下一年 |
| `title` / `unit` | 两行文字的模板 |
| `opacity` | 悬浮窗不透明度（0.1–1.0） |
| `last_modified` | 最后一次改年份的日期，保证 8 月 1 日只自动推一次 |

> 旧版配置（`{"gk_year": 2027, "opacity": 0.7}`）会自动迁移成高考，不需要手动改。

## 热更新

窗口开着的时候改配置，不用重启：

- 插件每 0.8 秒看一次 `config.json` 的修改时间，变了就重新读并应用；
- 所以设置页点「保存设置」后，桌面上那个悬浮窗会立刻变。

## 退出行为

- 启动器退出时会把所有插件收掉（宿主侧 `stopAll()`）；
- 插件本身还有父进程看门狗：启动器拉起它时会传 `--parent-pid`，
  每 2 秒检查一次宿主还在不在，宿主没了（含被强杀）就自己关闭；
- 窗口一关（Esc / 看门狗 / 宿主停止）进程就退出，不会留后台。

## 运行

由启动器拉起（推荐）：

```
plugins/countdown/ 放进 launcher/plugins/ 下，
「插件管理 → 打开」会执行 python countdown.py --parent-pid <启动器 pid>
```

也可以直接跑：

```powershell
.\.venv\Scripts\python.exe plugins\countdown\countdown.py
.\.venv\Scripts\python.exe plugins\countdown\countdown.py --status
# {"name":"高考","mode":"exam","days":189,"target":"2027-06-07",
#  "title":"距离2027年高考还有","unit":"189天","text":"距离2027年高考还有189天","opacity":0.7}
```

## 设置页（HTML）

设置页不直接读写文件，它通过启动器提供的**本地同源接口**操作：

| 接口 | 作用 |
|---|---|
| `GET /api/read?plugin=countdown` | 读当前配置 |
| `POST /api/write?plugin=countdown` | 保存（body 是配置 JSON） |
| `POST /api/run?plugin=countdown` | 启动插件 |
| `POST /api/stop?plugin=countdown` | 停止插件 |

启动器在 `127.0.0.1` 的随机端口上托管整个插件目录，所以设置页里的相对路径
（`style.css`、`../icon.svg`、`../plugin.json`）都能正常加载，也不存在跨域问题。

直接用浏览器打开 `settings/index.html` 时接口不可用，页面会自动进入只读模式
（能看、不能保存），方便单独调样式。

### 春节这类农历节日

程序只认公历日期。春节、端午、中秋按农历，所以设置里选「春节」预设后，
**请把日期改成当年的实际公历日期**（预设里填的是下一个春节）。

## 想改成 native 设置页？

把 `plugin.json` 的 `settings` 改成：

```json
"settings": { "type": "native", "entry": "settings.py", "title": "倒计时" }
```

插件的 `settings.py` 自己弹设置窗口即可——启动器侧只需要实现「调用 entry」这一步
（本期还没做，目前遇到 `native` 只会禁用设置按钮）。
