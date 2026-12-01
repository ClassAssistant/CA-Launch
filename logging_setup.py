"""启动器日志系统 —— 参考课表（Schedule4.0）的做法。

- 控制台：带 ANSI 颜色，级别 INFO 以上；
- 文件：`log/launcher_YYYY-MM-DD.log`，UTF-8，级别 INFO 以上，按天分文件；
- 启动时清理超过保留天数（默认 7 天）的旧日志；
- Qt 的 QML 警告/报错也收进日志（`qt` 这个 logger），
  这样插件设置页里的 JS 报错在日志里也能查到，而不只是闪一下控制台。

用法：`setup_logging(BASE_DIR / "log")`，重复调用是幂等的。
"""
from __future__ import annotations

import logging
import os
import re
import sys
from datetime import datetime, timedelta
from pathlib import Path
from typing import Optional

LOG_PREFIX = 'launcher'
DEFAULT_RETENTION_DAYS = 7
LOG_FORMAT = '%(asctime)s [%(levelname)-7s] %(name)s: %(message)s'
DATE_FORMAT = '%Y-%m-%d %H:%M:%S'

_FILE_RE = re.compile(rf'^{LOG_PREFIX}_(\d{{4}})-(\d{{2}})-(\d{{2}})\.log$')
_CONFIGURED_ATTR = '_launcher_logging_configured'


class ColoredFormatter(logging.Formatter):
    """带 ANSI 颜色的格式化器（只给终端用）。"""

    COLORS = {
        'DEBUG': '\033[93m',
        'INFO': '\033[36m',
        'WARNING': '\033[38;5;214m',
        'ERROR': '\033[91m',
        'CRITICAL': '\033[41m\033[97m',
    }
    RESET = '\033[0m'

    def format(self, record: logging.LogRecord) -> str:
        formatted = super().format(record)
        color = self.COLORS.get(record.levelname, '')
        return f'{color}{formatted}{self.RESET}' if color else formatted


def _ensure_utf8_streams() -> None:
    """控制台可能是 GBK，先把输出流改成 UTF-8，避免中文日志抛异常。"""
    for stream in (sys.stdout, sys.stderr):
        try:
            if stream is not None:
                stream.reconfigure(encoding='utf-8', errors='replace')
        except (AttributeError, ValueError):
            pass


def cleanup_old_logs(log_dir: Path, retention_days: int = DEFAULT_RETENTION_DAYS,
                     logger: Optional[logging.Logger] = None) -> int:
    """删除文件名日期早于「今天 - retention_days」的日志，返回删除数量。"""
    log = logger or logging.getLogger('launcher.logs')
    if retention_days <= 0:
        return 0
    if not log_dir.is_dir():
        return 0

    cutoff = datetime.now().date() - timedelta(days=retention_days)
    removed = 0
    for path in log_dir.iterdir():
        match = _FILE_RE.match(path.name)
        if not match:
            continue
        try:
            day = datetime(int(match.group(1)), int(match.group(2)),
                           int(match.group(3))).date()
        except ValueError:
            continue
        if day >= cutoff:
            continue
        try:
            path.unlink()
            removed += 1
        except OSError as exc:
            log.warning(f'删除旧日志失败：{path.name}（{exc}）')
    if removed:
        log.info(f'已清理 {removed} 个过期日志（保留 {retention_days} 天）')
    return removed


def setup_logging(log_dir: Path | str, retention_days: int = DEFAULT_RETENTION_DAYS,
                  console: bool = True) -> Path:
    """配置根 logger，返回当天日志文件路径。重复调用不会叠加 handler。"""
    log_dir = Path(log_dir)
    log_dir.mkdir(parents=True, exist_ok=True)

    _ensure_utf8_streams()

    log_path = log_dir / f"{LOG_PREFIX}_{datetime.now():%Y-%m-%d}.log"
    root = logging.getLogger()
    if getattr(root, _CONFIGURED_ATTR, False):
        return log_path

    root.setLevel(logging.DEBUG)

    file_handler = logging.FileHandler(log_path, encoding='utf-8')
    file_handler.setLevel(logging.INFO)
    file_handler.setFormatter(logging.Formatter(LOG_FORMAT, datefmt=DATE_FORMAT))
    root.addHandler(file_handler)

    # pythonw 下没有控制台，sys.stderr 为 None，跳过终端 handler
    if console and sys.stderr is not None:
        stream_handler = logging.StreamHandler(sys.stderr)
        stream_handler.setLevel(logging.INFO)
        stream_handler.setFormatter(ColoredFormatter(LOG_FORMAT, datefmt=DATE_FORMAT))
        root.addHandler(stream_handler)

    install_qt_handler()
    install_excepthooks()
    cleanup_old_logs(log_dir, retention_days)

    setattr(root, _CONFIGURED_ATTR, True)
    logging.getLogger('launcher').info(
        '日志系统已就绪，日志文件：%s', log_path)
    return log_path


def install_excepthooks() -> None:
    """把主线程和后台线程的未捕获异常都写进日志。

    线程里的异常默认只打到 stderr（GUI 打包后根本看不到），
    这里接住并记成 ERROR，排查时能在 log 里找到完整堆栈。
    """
    import threading

    thread_log = logging.getLogger('launcher.thread')

    def thread_hook(args) -> None:  # noqa: ANN001
        name = getattr(getattr(args, 'thread', None), 'name', '?')
        thread_log.error('线程 %s 未捕获异常', name,
                         exc_info=(args.exc_type, args.exc_value, args.exc_traceback))

    threading.excepthook = thread_hook

    def main_hook(exc_type, exc_value, exc_tb) -> None:  # noqa: ANN001
        if issubclass(exc_type, KeyboardInterrupt):
            return
        logging.getLogger('launcher').error('未捕获异常', exc_info=(exc_type, exc_value, exc_tb))

    sys.excepthook = main_hook


def install_qt_handler() -> bool:
    """把 Qt / QML 的消息接到日志里（logger 名：qt）。"""
    try:
        from PySide6.QtCore import QtMsgType, qInstallMessageHandler
    except ImportError:
        return False

    levels = {
        QtMsgType.QtDebugMsg: logging.DEBUG,
        QtMsgType.QtInfoMsg: logging.INFO,
        QtMsgType.QtWarningMsg: logging.WARNING,
        QtMsgType.QtCriticalMsg: logging.ERROR,
        QtMsgType.QtFatalMsg: logging.CRITICAL,
    }
    qt_log = logging.getLogger('qt')

    def handler(mode, context, message) -> None:  # noqa: ANN001
        level = levels.get(mode, logging.WARNING)
        location = ''
        try:
            if context is not None and context.file:
                location = f' ({context.file}:{context.line})'
        except Exception:  # noqa: BLE001
            location = ''
        qt_log.log(level, '%s%s', message, location)

    qInstallMessageHandler(handler)
    return True
