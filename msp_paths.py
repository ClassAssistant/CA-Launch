"""MSP 节点注册目录 —— 整个项目只有这一处定义。

规矩（见 README「MSP 节点注册目录」）：

    所有 MSP 节点一律注册到  <启动器根目录>/.msp/nodes/

不放在用户主目录（`~/.msp/nodes`）的原因：

- 跟着项目走：换机器、打包分发时节点列表不用重新收集；
- 好排查：出问题直接看项目目录里的 json；
- 和"自己人"隔离：机器上其它项目的 MSP 节点不会混进启动器的图里。

节点怎么用（插件里）：

    import sys
    from pathlib import Path
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))   # 启动器根目录
    from msp_paths import nodes_dir

    node = MSPNode("my_node", preset=Preset.LOCAL_TOOL,
                   nodes_dir=nodes_dir())

注意：目录里的 json 是运行时状态（端口、续租时间每次都变），**不入库**。
"""
from __future__ import annotations

from pathlib import Path

#: 启动器根目录（本文件所在目录）
BASE_DIR: Path = Path(__file__).resolve().parent

#: 项目内的 MSP 根目录
MSP_DIR: Path = BASE_DIR / ".msp"

#: 节点声明目录：一个节点一个 json
NODES_DIR: Path = MSP_DIR / "nodes"


def nodes_dir(create: bool = True) -> str:
    """返回节点声明目录的绝对路径，顺手确保目录存在。"""
    if create:
        NODES_DIR.mkdir(parents=True, exist_ok=True)
    return str(NODES_DIR)
