# 自动关机（课堂助手插件）

到设定时间弹出一个提醒窗口，倒计时结束后自动关机；倒计时期间可以取消。

![提醒窗口](../../docs/screenshots/plugin-autoshutdown.png)

## 行为

1. 插件常驻后台，每秒检查一次是否到点；
2. 到点后弹出无边框提醒窗，显示剩余秒数（默认 20 秒，可配 5–300）；
3. 这 20 秒里可以：

   | 操作 | 结果 |
   |---|---|
   | 点「取消关机」或按 `Esc` | 关闭窗口，**不关机**，继续等下一次 |
   | 点「立即关机」 | 跳过等待，马上关机 |
   | 什么都不做 | 倒计时归零后自动关机 |

4. 窗口始终置顶、居中显示，底部有一条随倒计时缩短的进度条。

## 配置

```json
{
  "enabled": true,
  "time": "22:00",
  "daily": true,
  "countdown": 20,
  "dryRun": false,
  "lastFired": "",
  "previewOnce": false
}
```

| 字段 | 说明 |
|---|---|
| `enabled` | 是否启用（关掉后设置保留） |
| `time` | 关机时间，`HH:MM`（也接受 `7:5`、全角冒号，会自动规范成 `07:05`） |
| `daily` | `true` 每天重复；`false` 只在今天生效一次 |
| `countdown` | 提醒窗口的倒计时秒数，5–300 |
| `dryRun` | 测试模式：走到最后一步但**不真正关机** |
| `lastFired` | 最近触发的日期，防止同一天重复触发（由插件自己写） |
| `previewOnce` | 设置页「试一试」用，`true` 时立即弹一次窗口（插件用完会清掉） |

### 时间规则

| 现在 | 设定 22:00，每天 | 设定 22:00，仅一次 |
|---|---|---|
| 20:00 | 今天 22:00 | 今天 22:00 |
| 23:30 | 明天 22:00 | **不触发**（设置页会提示） |

## 测试模式（强烈建议先用一次）

第一次用请打开 **测试模式**（或在设置页点「试一试」）：

- 「试一试」会保存当前设置并让插件立刻弹一次窗口，倒计时结束只打印一条日志，**不会关机**；
- 打开 `dryRun` 后，即使到点也只是走完流程不关机，确认没问题再关掉。

## MSP 节点

插件运行时会把自己注册成一个 **MSP 节点**，对外只提供一个工具：

| 项 | 值 |
|---|---|
| 节点 id | `autoshutdown` |
| 工具 | `shutdown` |
| 参数 | `reason`（可选，显示在提醒窗口）、`seconds`（可选，0 表示用插件设置里的倒计时） |
| 返回 | `{"status":"ok","countdown":20,"message":"已弹出关机提醒，20 秒后关机（可取消）"}` |

调用后**立即返回**，不会阻塞到关机；真正的关机在倒计时结束后发生，期间用户可以取消。

### 客户端怎么调

```python
from msp import MSPNode, Preset

client = MSPNode("my_node", preset=Preset.LOCAL_AI)   # 带发现能力的节点
client.start()

# 等连上 autoshutdown 后调用
result = client.call("autoshutdown", "shutdown",
                     {"reason": "教务处统一下课", "seconds": 30}, timeout=10.0)
print(result.structured)
```

### 实现要点

- 角色是 `Preset.LOCAL_TOOL`：只提供工具、不主动发现别人（accept-only）；
- MSP 在**后台线程**里调用工具，所以工具函数里只 `emit` 一个 Qt 信号，
  窗口创建在主线程完成（Qt 自动排队），避免跨线程操作控件；
- 没安装 `msp-py` 时**静默降级**：插件照常按时间关机，只是不接入 MSP 网络；
- 配置里 `"msp": false` 可以不启动节点；
- 节点地址形如 `127.0.0.1:11339`，由 MSP 自动分配；
- **注册文件写在 `<启动器根目录>/.msp/nodes/autoshutdown.json`**（不是 `~/.msp`），
  路径统一由 `msp_paths.nodes_dir()` 给出，规矩见启动器 README 的「MSP 节点注册目录」。

> 依赖：`.venv\Scripts\python.exe -m pip install msp-py`
## 限制

- **插件随启动器退出**：启动器关闭后插件进程结束，到点不会关机。
  要让它生效，得让启动器一直开着（可以最小化）。
- 关机是直接调用系统 `shutdown /s /t 0`，不会给未保存的文档留时间，请在关机前保存工作。
- 只在 Windows 上验证过（其他平台走 `shutdown -h now`）。

## 运行

```powershell
# 由启动器拉起（推荐）
# 「插件管理 → 打开」执行：python autoshutdown.py --parent-pid <启动器 pid>

# 独立运行（按配置调度）
.\.venv\Scripts\python.exe plugins\autoshutdown\autoshutdown.py

# 立刻弹一次提醒窗口，走完不关机
.\.venv\Scripts\python.exe plugins\autoshutdown\autoshutdown.py --preview --dry-run

# 查看状态
.\.venv\Scripts\python.exe plugins\autoshutdown\autoshutdown.py --status
# {"enabled": true, "time": "22:00", "daily": true, "countdown": 20, "dryRun": false, "next": "2026-11-30 22:00"}
```

## 设置页（HTML）

设置页通过启动器的本地同源接口读写配置：

| 接口 | 作用 |
|---|---|
| `GET /api/read?plugin=autoshutdown` | 读当前配置 |
| `POST /api/write?plugin=autoshutdown` | 保存（宿主会与已有配置合并，`lastFired` 不会丢） |
| `POST /api/run?plugin=autoshutdown` | 启动插件 |

「试一试」的实现：先把 `previewOnce: true` 写进配置，再调 `/api/run`；
插件无论是被启动还是已经在跑（会热加载配置），看到这个标记就弹一次窗口并把它清掉。

直接用浏览器打开 `settings/index.html` 时接口不可用，页面进入只读模式。
