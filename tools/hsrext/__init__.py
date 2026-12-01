"""`hsrext` —— HSR `ENCR` block 解包（macOS 原生，无虚拟机）。

模块：
  crypto   Mr0k 解密 + AES-128 逆变换（常量运行时从 AnimeStudio 源码解析）
  oodle    libooz.dylib 的 ctypes 封装（不可重入 → 进程级锁）
  bundle   ENCR 多 bundle 容器解析 + 块解压 + 节点切分
  export   CLI：按 block 清单批量解包，落 CAB 树与 manifest.json
"""

from .bundle import Block, Bundle, BundleError, Node, parse_container, safe_relative_path
from .crypto import Constants, CryptoError, decrypt_mr0k, is_mr0k, load_constants
from .oodle import Oodle, OodleError

__all__ = [
    "Block",
    "Bundle",
    "BundleError",
    "Constants",
    "CryptoError",
    "Node",
    "Oodle",
    "OodleError",
    "decrypt_mr0k",
    "is_mr0k",
    "load_constants",
    "parse_container",
    "safe_relative_path",
]
