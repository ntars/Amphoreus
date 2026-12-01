"""Oodle 解压封装：ctypes 调本机 libooz.dylib。

两条硬约束来自手册 0.6.4：

1. `Ooz_Decompress` **不可重入**。并发调用会破坏 CPython 堆（SIGSEGV /
   POINTER_BEING_FREED_WAS_NOT_ALLOCATED）。这里用进程级 `threading.Lock`
   把所有解压串行化；并行度只来自 IO 与解压重叠，不来自多线程解压。
2. 传给解码器的容量必须**精确等于**声明长度，多一个字节都判失败；但输出缓冲区
   多分配 64KB，让越界写落在自己的 slack 里而不是分配器元数据。这是两行代码，
   不是一件事。
"""

from __future__ import annotations

import ctypes
import threading
from pathlib import Path

SLACK_BYTES = 0x10000
_DECOMPRESS_LOCK = threading.Lock()


class OodleError(RuntimeError):
    """动态库缺失、未导出符号或解压长度不符。"""


class Oodle:
    """单个 libooz 句柄。全进程共用一个实例即可（内部有锁）。"""

    def __init__(self, library: Path) -> None:
        path = Path(library)
        if not path.is_file():
            raise OodleError(f"找不到 Oodle 动态库：{path}")
        try:
            self._lib = ctypes.CDLL(str(path))
        except OSError as exc:  # library load disallowed by system policy 等
            raise OodleError(
                f"libooz 加载失败：{exc}；按手册 0.6.3 三步走："
                f"xattr -d com.apple.quarantine → codesign --force --sign - → CDLL"
            ) from exc
        if not hasattr(self._lib, "Ooz_Decompress"):
            raise OodleError(f"{path} 未导出 Ooz_Decompress")
        fn = self._lib.Ooz_Decompress
        fn.restype = ctypes.c_int
        fn.argtypes = [
            ctypes.c_void_p,   # compressedBuffer
            ctypes.c_size_t,   # compressedBufferSize
            ctypes.c_void_p,   # decompressedBuffer
            ctypes.c_size_t,   # decompressedBufferSize（必须精确）
            ctypes.c_int,      # fuzzSafe
            ctypes.c_int,      # checkCRC
            ctypes.c_int,      # verbosity
            ctypes.c_void_p,   # rawBuffer
            ctypes.c_size_t,   # rawBufferSize
            ctypes.c_void_p,   # fpCallback
            ctypes.c_void_p,   # callbackUserData
            ctypes.c_void_p,   # decoderMemory
            ctypes.c_size_t,   # decoderMemorySize
            ctypes.c_int,      # threadPhase（3 = 单线程末段）
        ]
        self._fn = fn
        self.path = path

    def decompress(self, source: bytes, expected_size: int) -> bytes:
        if expected_size <= 0:
            raise OodleError(f"声明长度非法：{expected_size}")
        source_buffer = (ctypes.c_ubyte * len(source)).from_buffer_copy(source)
        # 容量精确，缓冲区多 64KB（手册 0.6.4 第 2 条）
        output_buffer = (ctypes.c_ubyte * (expected_size + SLACK_BYTES))()
        with _DECOMPRESS_LOCK:
            written = self._fn(
                source_buffer,
                len(source),
                output_buffer,
                expected_size,
                1,   # fuzzSafe
                0,   # checkCRC
                0,   # verbosity
                None,
                0,
                None,
                None,
                None,
                0,
                3,
            )
        if written != expected_size:
            raise OodleError(
                f"Oodle 解压长度不符：{written} != {expected_size}，"
                f"输入头部 {source[:16].hex()}"
            )
        return bytes(output_buffer[:expected_size])
