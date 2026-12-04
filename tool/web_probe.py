#!/usr/bin/env python3
"""web_probe —— 在真实浏览器里把 PWA 的十个状态各截一张，并量化「画出了什么」。

为什么需要它：`gate_pixel` 比的是工程自己的基线图，只能证明「没变」；widget 测试
跑不了 `ui.instantiateImageCodec` 的真实异步；`--virtual-time-budget` 的 headless
截图会让图片解码线程饿死，拿到的永远是加载页。这个脚本用 CDP 打开真实页面、
按墙钟时间等待、再截图统计。

判据：每个状态唯一颜色 ≥ 5000（真贴图有渐变/抗锯齿/文字），否则视为色块兜底。

    python3 tool/web_probe.py                 # 构建产物存在时直接跑
    python3 tool/web_probe.py --serve-only     # 只起本地服务器
    python3 tool/web_probe.py --json           # 机器可读结果

前置：`flutter build web --release`，以及 Chrome（默认取 macOS 安装路径）。
产物：`build/web_probe/<state>.png` + `build/web_probe/report.json`。
"""
from __future__ import annotations

import argparse
import asyncio
import base64
import collections
import io
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time

try:
    import websockets
    import requests
except ImportError:  # pragma: no cover
    print("需要 websockets 与 requests：pip3 install websockets requests", file=sys.stderr)
    raise

try:
    from PIL import Image
except ImportError:  # pragma: no cover
    print("需要 Pillow：pip3 install Pillow", file=sys.stderr)
    raise

CHROME_CANDIDATES = (
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "/usr/bin/google-chrome",
    "/usr/bin/chromium",
    "/usr/bin/chromium-browser",
)

STATES = (
    "entrance",
    "catalog",
    "bookletCover",
    "bookletPage",
    "star",
    "talk",
    "wikiDialog",
    "wikiError",
    "mail",
    "reward",
)

MIN_COLORS = 5000


def chrome_path() -> str:
    for path in CHROME_CANDIDATES:
        if os.path.exists(path):
            return path
    raise SystemExit("找不到 Chrome，请用 --chrome 指定")


def free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def start_server(root: str) -> tuple[subprocess.Popen, int]:
    port = free_port()
    proc = subprocess.Popen(
        [sys.executable, "-m", "http.server", str(port)],
        cwd=root,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    for _ in range(40):
        try:
            requests.get(f"http://127.0.0.1:{port}/index.html", timeout=1)
            return proc, port
        except Exception:
            time.sleep(0.15)
    proc.terminate()
    raise SystemExit("本地服务器起不来")


async def probe(port: int, out_dir: str, chrome: str, wait: float) -> list[dict]:
    debug_port = free_port()
    profile = tempfile.mkdtemp(prefix="amph-probe-")
    proc = subprocess.Popen(
        [
            chrome,
            "--headless=new",
            "--disable-gpu",
            "--hide-scrollbars",
            f"--remote-debugging-port={debug_port}",
            "--window-size=1920,1080",
            "--no-first-run",
            "--no-default-browser-check",
            f"--user-data-dir={profile}",
            "about:blank",
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    rows: list[dict] = []
    try:
        tabs = None
        for _ in range(120):
            try:
                tabs = requests.get(f"http://127.0.0.1:{debug_port}/json", timeout=1).json()
                if tabs:
                    break
            except Exception:
                time.sleep(0.25)
        if not tabs:
            raise SystemExit("Chrome 调试端口没起来")

        async with websockets.connect(tabs[0]["webSocketDebuggerUrl"], max_size=1 << 27) as ws:
            counter = [0]

            async def send(method: str, params: dict | None = None) -> dict:
                counter[0] += 1
                await ws.send(json.dumps({"id": counter[0], "method": method, "params": params or {}}))
                while True:
                    msg = json.loads(await ws.recv())
                    if msg.get("id") == counter[0]:
                        return msg.get("result", {})

            await send("Page.enable")
            await send("Runtime.enable")
            await send(
                "Emulation.setDeviceMetricsOverride",
                {"width": 1920, "height": 1080, "deviceScaleFactor": 1, "mobile": False},
            )

            for state in STATES:
                # 换 query 强制整页重载：只改 hash 不会重跑 initState，读不到新状态。
                await send(
                    "Page.navigate",
                    {"url": f"http://127.0.0.1:{port}/index.html?r={state}#{state}"},
                )
                await asyncio.sleep(wait)
                shot = await send("Page.captureScreenshot", {"format": "png"})
                raw = base64.b64decode(shot["data"])
                png_path = os.path.join(out_dir, f"{state}.png")
                with open(png_path, "wb") as fh:
                    fh.write(raw)

                image = Image.open(io.BytesIO(raw)).convert("RGB")
                colors = collections.Counter(image.getdata())
                total = image.size[0] * image.size[1]
                top_color, top_count = colors.most_common(1)[0]
                rows.append(
                    {
                        "state": state,
                        "uniqueColors": len(colors),
                        "dominant": list(top_color),
                        "dominantShare": round(top_count / total, 4),
                        "bytes": len(raw),
                        "png": png_path,
                        "ok": len(colors) >= MIN_COLORS,
                    }
                )
                status = "OK" if rows[-1]["ok"] else "BLOCKY"
                print(
                    f"{status:6s} {state:12s} colors={len(colors):7d} "
                    f"dominant={top_color} {top_count * 100 / total:5.1f}%"
                )
    finally:
        proc.terminate()
        shutil.rmtree(profile, ignore_errors=True)
    return rows


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", default="build/web", help="构建产物目录")
    parser.add_argument("--out", default="build/web_probe", help="截图输出目录")
    parser.add_argument("--chrome", default=None)
    parser.add_argument("--wait", type=float, default=7.0, help="每个状态的墙钟等待秒数")
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--serve-only", action="store_true")
    args = parser.parse_args()

    if not os.path.isdir(args.root):
        raise SystemExit(f"缺少构建产物 {args.root}，先跑 flutter build web --release")

    os.makedirs(args.out, exist_ok=True)
    chrome = args.chrome or chrome_path()

    if args.serve_only:
        proc, port = start_server(args.root)
        print(f"serving {args.root} on http://127.0.0.1:{port}")
        try:
            proc.wait()
        except KeyboardInterrupt:
            proc.terminate()
        return 0

    server, port = start_server(args.root)
    try:
        rows = asyncio.run(probe(port, args.out, chrome, args.wait))
    finally:
        server.terminate()

    report = {
        "schema": "amphoreus/web-probe@1",
        "minColors": MIN_COLORS,
        "states": rows,
        "ok": all(r["ok"] for r in rows),
    }
    with open(os.path.join(args.out, "report.json"), "w", encoding="utf-8") as fh:
        json.dump(report, fh, ensure_ascii=False, indent=1)

    if args.json:
        print(json.dumps(report, ensure_ascii=False))
    else:
        passed = sum(1 for r in rows if r["ok"])
        print(f"web_probe states={len(rows)} ok={passed} report={args.out}/report.json")
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
