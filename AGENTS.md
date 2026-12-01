# 开发约定（给 AI 助手和新加入的人）

## 1. 每次改代码都要提交

**动过代码就立即 `git commit`，不要攒着。**

- 一个提交做一件完整的事：改完 → 自测 → 提交；
- 不要出现"改了一堆散着没提交"的状态；
- 提交前先看一眼 `git status`，确认没混进运行时文件；
- 提交信息格式：`type(scope): 中文描述`，type 用 `feat` / `fix` / `refactor` / `docs` / `chore` / `perf`，
  例如 `fix(msp): 节点图面板圆角改用 SDF 遮罩裁切`。

**推送**：默认只在本地提交；用户明确说"推到 GitHub"时再 `git push`。

## 2. 改完要验证

- QML / 界面改动：`python main.py --page <0-3> --screenshot _chk.png` 跑一遍四个页面，确认没有
  `file://... TypeError` 这类报错；
- 插件改动：带 `--dry-run` 跑一次，必要时用 `--status` 看输出；
- 涉及 MSP 的改动：起插件后用 `自动化 → MSP 管理` 的节点图确认节点出现、状态在线。

## 3. 不要提交这些

`.gitignore` 已经挡住：`.venv/`、`__pycache__/`、`config/`、`.msp/`、`_shot_*.png`、`plugins/*/config.json`、`*.token`、`documents/`。
新增文件前先确认它们是"源码"还是"运行时产物"。

## 4. MSP 节点注册目录

所有 MSP 节点的声明文件一律放在 `<启动器根目录>/.msp/nodes/`，不要用 `~/.msp`，
代码里统一走 `msp_paths.nodes_dir()`。详见 README「MSP 节点注册目录（约定）」。

## 5. 第三方代码

`tools/mspgraph/` 是上游 [MSP-NodeNetworkVisualization](https://github.com/WenJin6470/MSP-NodeNetworkVisualization)
的 `HTML/` 快照。**不要直接改这个目录**，改动会在一同步就被覆盖：

- 只是个 UI 调整 → 在 `AutomationPage.qml` 的 `onLoadingChanged` 里注入 CSS；
- 是功能改动 → 去上游仓库改，再 `python tools/sync_mspgraph.py` 同步过来。
