# 高考倒计时（课堂助手插件）

无边框悬浮小窗，显示「距离 XXXX 年高考还有 N 天」。从电子课表项目的
`schedule_countdown.py` 抽出来，改成课堂助手启动器的插件。

![效果](docs/plugin-countdown.png)

## 行为

- 白底、无边框、半透明（默认 70%），按屏幕分辨率等比放大字号；
- 鼠标拖拽移动，`Esc` 关闭；
- 每年 **8 月 1 日**自动把高考年份 +1，且当天只推一次；
- 高考日期固定按 **6 月 7 日**算，天数按日期差计算（一天之内数值稳定）。

## 目录结构

```
countdown/
├─ plugin.json          清单
├─ countdown.py         入口（可独立运行）
├─ config.json          配置（首次保存设置后生成）
├─ icon.svg             图标
└─ settings/
   ├─ index.html        设置页（HTML 形式）
   ├─ style.css
   └─ app.js
```

## plugin.json

```json
{
  "id": "countdown",              // 必须与目录名一致
  "name": "高考倒计时",
  "version": "1.0.0",
  "author": "课堂助手",
  "description": "…",
  "icon": "icon.svg",
  "runtime": "python",
  "entry": "countdown.py",
  "settings": {
    "type": "html",               // html = 宿主嵌入 HTML 设置页
    "entry": "settings/index.html",
    "title": "高考倒计时"
  }
}
```

`settings.type` 是本项目约定的两种形态之一：

| type | 含义 |
|---|---|
| `html` | 插件只提供 HTML 设置页，由启动器托管并在标签里打开（本插件用的这种） |
| `native` | 插件自带设置窗口，启动器只负责调起它的入口（本期只登记，没有实现跳转） |

## 运行

由启动器拉起（推荐）：

```
launcher/plugins/countdown/ 放进 launcher/plugins/ 下即可，
启动器「插件管理 → 打开」会执行 python countdown.py。
```

也可以直接跑：

```powershell
.\.venv\Scripts\python.exe plugins\countdown\countdown.py
.\.venv\Scripts\python.exe plugins\countdown\countdown.py --status
# {"gk_year": 2027, "days": 190, "exam_date": "2027-06-07", "opacity": 0.7}
```

`--status` 只打印一行 JSON，方便宿主或脚本读取当前状态。

## 设置页（HTML）

设置页不直接读写文件，它通过启动器提供的**本地同源接口**操作：

| 接口 | 作用 |
|---|---|
| `GET /api/read?plugin=countdown` | 读当前配置 |
| `POST /api/write?plugin=countdown` | 保存（body 是配置 JSON） |
| `POST /api/run?plugin=countdown` | 启动插件 |
| `POST /api/stop?plugin=countdown` | 停止插件 |

启动器在 `127.0.0.1` 的随机端口上托管整个插件目录，所以设置页里的相对路径
（`style.css`、`../icon.svg`）都能正常加载，也不存在跨域问题。

直接用浏览器打开 `settings/index.html` 时接口不可用，页面会自动进入只读模式
（能看、不能保存），方便单独调样式。

## 热更新

窗口开着的时候改配置，不用重启：

- 插件每 0.8 秒看一次 `config.json` 的修改时间，变了就重新读并应用
  （年份、不透明度、天数立刻更新）；
- 所以设置页点「保存设置」后，桌面上那个悬浮窗会直接变。

## 退出行为

- 启动器退出时会把所有插件收掉（宿主侧 `stopAll()`）；
- 插件本身还有父进程看门狗：启动器拉起它时会传 `--parent-pid`，
  每 2 秒检查一次宿主还在不在，宿主没了（含被强杀）就自己关闭；
- 窗口一关（Esc / 看门狗 / 宿主停止）进程就退出，不会留后台。

## 配置

```json
{
  "gk_year": 2027,
  "opacity": 0.7,
  "last_modified": "2026-08-01"
}
```

- `gk_year`：目标高考年份（2026–2075）；
- `opacity`：悬浮窗不透明度（0.3–1.0）；
- `last_modified`：最后一次改年份的日期，用来保证 8 月 1 日只自动推一次。

## 想改成 native 设置页？

把 `plugin.json` 的 `settings` 改成：

```json
"settings": { "type": "native", "entry": "settings.py", "title": "高考倒计时" }
```

插件的 `settings.py` 自己弹设置窗口即可——启动器侧只需要实现「调用 entry」这一步
（本期还没做，目前遇到 `native` 只会禁用设置按钮）。
