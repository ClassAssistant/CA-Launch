#!/usr/bin/env python3
"""课堂助手启动器（PySide6 + QML）。

无边框窗口 + PCL2 风格动效，负责管理插件：一键启动、自启动清单、
插件市场（Cloudflare R2 + Gitee 镜像）、MSP 节点可视化与日志。

用法：
    python main.py                      # 正常启动
    python main.py --page 2             # 起始页：0 首页 1 插件 2 自动化 3 关于
    python main.py --screenshot a.png   # 渲染截图后退出（可配 --offscreen）
"""
from __future__ import annotations

import argparse
import json
import logging
import os
import platform
import sys

from PySide6.QtCore import Property, QObject, Qt, QTimer, QUrl, Slot, qVersion
from PySide6.QtGui import QColor, QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtQuick import QQuickWindow  # noqa: F401  确保 QML Window 按 QQuickWindow 包装
from PySide6.QtWebEngineQuick import QtWebEngineQuick

from autostart_store import AutostartStore
from launcher_settings import LauncherSettings
from logging_setup import setup_logging
from market import Market
from msp_graph_host import MspGraphHost
from msp_paths import nodes_dir
from plugin_store import PluginStore, start_plugin_server

BASE_DIR = os.path.dirname(os.path.abspath(__file__))

#: 启动器版本（关于页显示）
APP_VERSION = "1.0.0"
QML_DIR = os.path.join(BASE_DIR, "qml")
PLUGINS_DIR = os.path.join(BASE_DIR, "plugins")


class WindowController(QObject):
    """把 QWindow 的系统能力暴露给 QML（无边框窗口的拖动与缩放）。"""

    _EDGES = {
        "left": Qt.LeftEdge,
        "right": Qt.RightEdge,
        "top": Qt.TopEdge,
        "bottom": Qt.BottomEdge,
        "top-left": Qt.LeftEdge | Qt.TopEdge,
        "top-right": Qt.RightEdge | Qt.TopEdge,
        "bottom-left": Qt.LeftEdge | Qt.BottomEdge,
        "bottom-right": Qt.RightEdge | Qt.BottomEdge,
    }

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._window = None

    def attach(self, window) -> None:
        self._window = window
        if hasattr(window, "setColor"):
            window.setColor(QColor(0, 0, 0, 0))

    @Slot()
    def minimize(self) -> None:
        if self._window is not None:
            self._window.showMinimized()

    @Slot()
    def toggleMaximize(self) -> None:
        if self._window is None:
            return
        # 注意：不能用 visibility() == Qt.WindowMaximized 判断——
        # visibility() 返回 Qt.WindowState，而 Qt.WindowMaximized 属于 Qt.WindowType，
        # 两者在 PySide6 里不是同一枚举，比较恒为 False，会导致第二次点击又"最大化"一次。
        state = self._window.windowState()
        if state & Qt.WindowState.WindowMaximized:
            self._window.showNormal()
        else:
            self._window.showMaximized()

    @Slot()
    def closeWindow(self) -> None:
        if self._window is not None:
            self._window.close()

    # ── 托盘相关：显示 / 隐藏 / 退出 ──────────────────────
    @Slot()
    def showMainWindow(self) -> None:
        if self._window is None:
            return
        try:
            self._window.setProperty("hiddenAtBoot", False)
        except RuntimeError:
            pass
        self._window.show()
        self._window.raise_()
        self._window.requestActivate()

    @Slot()
    def hideMainWindow(self) -> None:
        if self._window is not None:
            self._window.hide()

    @Slot()
    def quitApp(self) -> None:
        QGuiApplication.quit()

    @Slot()
    def startSystemMove(self) -> None:
        if self._window is not None:
            self._window.startSystemMove()

    @Slot(str)
    def startSystemResize(self, edge: str) -> None:
        if self._window is None:
            return
        flags = self._EDGES.get(edge)
        if flags is not None:
            self._window.startSystemResize(flags)


class Runtime(QObject):
    """启动期只读参数，供 QML 读取。"""

    def __init__(self, page: int, allow_autostart: bool = True,
                 start_hidden: bool = False) -> None:
        super().__init__()
        self._page = page
        self._allow_autostart = allow_autostart
        self._start_hidden = start_hidden
        self._version = APP_VERSION
        self._app_dir = BASE_DIR
        self._log_dir = os.path.join(BASE_DIR, 'log')
        self._qt_version = qVersion()
        self._python_version = platform.python_version()

    @Property(int, constant=True)
    def page(self) -> int:
        return self._page

    @Property(bool, constant=True)
    def allowAutostart(self) -> bool:
        """截图/离屏运行时不自启动插件，避免污染画面。"""
        return self._allow_autostart

    @Property(str, constant=True)
    def version(self) -> str:
        """启动器版本号。"""
        return self._version

    @Property(str, constant=True)
    def appDir(self) -> str:
        """程序所在目录。"""
        return self._app_dir

    @Property(str, constant=True)
    def logDir(self) -> str:
        """日志目录。"""
        return self._log_dir

    @Property(str, constant=True)
    def qtVersion(self) -> str:
        """Qt 运行时版本。"""
        return self._qt_version

    @Property(str, constant=True)
    def pythonVersion(self) -> str:
        """Python 版本。"""
        return self._python_version

    @Property(bool, constant=True)
    def startHidden(self) -> bool:
        """启动时直接进托盘（由「启动后进托盘」+ 自启动清单共同决定）。"""
        return self._start_hidden


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="课堂助手启动器（界面骨架）")
    parser.add_argument("--page", type=int, default=0, help="起始页面 0-3")
    parser.add_argument("--screenshot", metavar="PATH", help="渲染截图到指定文件后退出")
    parser.add_argument("--screenshot-delay", type=int, default=900, help="截图前等待毫秒数")
    parser.add_argument("--offscreen", action="store_true", help="使用 offscreen 平台（无窗口截图）")
    return parser


def wire_plugin_cleanup(app: QGuiApplication, plugins: PluginStore, httpd) -> None:
    """应用退出时收掉所有插件，并关掉设置页的本地服务。"""

    def _cleanup() -> None:
        plugins.stopAll()
        httpd.shutdown()

    app.aboutToQuit.connect(_cleanup)


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)

    log_path = setup_logging(os.path.join(BASE_DIR, "log"))
    log = logging.getLogger("launcher")
    log.info("=" * 60)
    log.info("课堂助手启动：python=%s", sys.executable)
    log.info("程序目录：%s", BASE_DIR)
    log.info("参数：page=%s screenshot=%s offscreen=%s",
             args.page, bool(args.screenshot), args.offscreen)

    if args.offscreen:
        os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
        os.environ.setdefault("QT_QUICK_BACKEND", "software")
        # offscreen 平台默认没有字体库，手工指到系统字体目录
        os.environ.setdefault("QT_QPA_FONTDIR",
                              os.path.join(os.environ.get("WINDIR", r"C:\Windows"), "Fonts"))

    # WebEngine 必须在创建 QGuiApplication 之前初始化，否则 QML 里的
    # WebEngineView（插件设置页）无法创建渲染进程。
    QtWebEngineQuick.initialize()

    app = QGuiApplication(sys.argv[:1])
    app.setApplicationName("课堂助手")

    engine = QQmlApplicationEngine()
    engine.addImportPath(QML_DIR)

    controller = WindowController()
    autostart = AutostartStore(os.path.join(BASE_DIR, "config", "autostart.json"))
    # MSP 管理页的可视化：托管一份 msp-graph 的 agent 服务
    msp_graph = MspGraphHost(
        tool_dir=os.path.join(BASE_DIR, "tools", "mspgraph"),
        config_dir=os.path.join(BASE_DIR, "config"),
        nodes_dir=nodes_dir(),
        plugins_dir=PLUGINS_DIR,
    )
    settings = LauncherSettings(os.path.join(BASE_DIR, "config", "launcher.json"))

    # 启动时是否直接进托盘：
    #   开了「启动后进托盘」+ 插件自启动开着 + 当前清单里有插件 → 隐藏窗口
    #   任何一个不满足（关掉自启动、清单为空、截图运行）→ 正常显示窗口
    start_hidden = False
    if settings.startToTray and not (args.screenshot or args.offscreen):
        try:
            state = json.loads(autostart.activeJson())
            ids = (state.get("list") or {}).get("plugins") or []
            start_hidden = bool(state.get("enabled")) and len(ids) > 0
        except (ValueError, TypeError):
            start_hidden = False

    runtime = Runtime(args.page,
                      allow_autostart=not (args.screenshot or args.offscreen),
                      start_hidden=start_hidden)
    plugins = PluginStore(PLUGINS_DIR)
    market = Market(plugins, PLUGINS_DIR)
    # 插件设置页由本地回环服务托管（随机端口），页面与接口同源
    base_url, plugin_httpd = start_plugin_server(plugins)
    plugins.set_base_url(base_url)

    wire_plugin_cleanup(app, plugins, plugin_httpd)

    engine.rootContext().setContextProperty("Win", controller)
    engine.rootContext().setContextProperty("Runtime", runtime)
    engine.rootContext().setContextProperty("Plugins", plugins)
    engine.rootContext().setContextProperty("Autostart", autostart)
    engine.rootContext().setContextProperty("AppSettings", settings)
    engine.rootContext().setContextProperty("MspGraph", msp_graph)
    engine.rootContext().setContextProperty("Market", market)

    engine.load(QUrl.fromLocalFile(os.path.join(QML_DIR, "Launcher", "Main.qml")))
    if not engine.rootObjects():
        log.error("QML 加载失败：请检查上面的报错信息")
        print("QML 加载失败：请检查上面的报错信息。", file=sys.stderr)
        return 1

    window = engine.rootObjects()[0]
    controller.attach(window)
    log.info("主窗口已创建（start_hidden=%s），进入事件循环", start_hidden)

    # 可视化服务：晚一点起，别跟窗口首帧抢 IO；进程随启动器一起退出
    app.aboutToQuit.connect(msp_graph.stop)
    if not (args.screenshot or args.offscreen):
        QTimer.singleShot(400, msp_graph.start)

    if args.screenshot:
        def shoot() -> None:
            image = window.grabWindow()
            if image.isNull():
                print("截图失败：grabWindow() 返回空图像。", file=sys.stderr)
                app.exit(2)
                return
            if not image.save(args.screenshot):
                print(f"截图保存失败：{args.screenshot}", file=sys.stderr)
                app.exit(3)
                return
            print(f"已保存截图：{args.screenshot} ({image.width()}x{image.height()})")
            app.exit(0)

        QTimer.singleShot(args.screenshot_delay, shoot)

    app.aboutToQuit.connect(lambda: log.info("课堂助手退出"))
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())