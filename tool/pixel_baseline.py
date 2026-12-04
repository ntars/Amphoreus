#!/usr/bin/env python3
"""pixel_baseline —— 用真实浏览器渲染，产出像素基线（R-AMP-05 S1/S2 的 diff=0 依据）。

基线不是「手工写死的一行 JSON」，而是十态各一张 1920×1080 的真截图 +
一份带 sha256 的清单。`tool/pixel_check.py` 会重新渲染并与它逐像素比对，
`tool/gate_pixel.dart` 只信这份比对结果。

    python3 tool/pixel_baseline.py                 # 重建全部基线
    python3 tool/pixel_baseline.py --states catalog,bookletPage
    python3 tool/pixel_baseline.py --check         # 只报告漂移，不覆盖

前置：`flutter build web --release` + Chrome。
产物：`test/baseline/pixel/<state>.png` + `test/baseline/pixel_result.json`。
"""
from __future__ import annotations

import argparse
import asyncio
import base64
import hashlib
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time

import requests
import websockets
from PIL import Image

DEFAULT_STATES = (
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
CHROME_CANDIDATES = (
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "/usr/bin/google-chrome",
    "/usr/bin/chromium",
    "/usr/bin/chromium-browser",
)
VIEWPORT = (1920, 1080)
BASELINE_DIR = "test/baseline/pixel"
MANIFEST = "test/baseline/pixel_result.json"


def chrome_path() -> str:
    for path in CHROME_CANDIDATES:
        if os.path.exists(path):
            return path
    raise SystemExit("找不到 Chrome")


def chrome_version(chrome: str) -> str:
    out = subprocess.run([chrome, "--version"], capture_output=True, text=True, check=False)
    text = (out.stdout or out.stderr).strip()
    return text.split()[-1] if text else "unknown"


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


async def capture(port: int, chrome: str, wait: float, states: tuple[str, ...]) -> dict[str, bytes]:
    """逐态真实渲染并截图，返回 state -> PNG bytes。"""
    debug_port = free_port()
    profile = tempfile.mkdtemp(prefix="amph-pix-")
    proc = subprocess.Popen(
        [
            chrome,
            "--headless=new",
            "--disable-gpu",
            "--hide-scrollbars",
            f"--remote-debugging-port={debug_port}",
            f"--window-size={VIEWPORT[0]},{VIEWPORT[1]}",
            "--no-first-run",
            "--no-default-browser-check",
            f"--user-data-dir={profile}",
            "about:blank",
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    shots: dict[str, bytes] = {}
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
            await send(
                "Emulation.setDeviceMetricsOverride",
                {
                    "width": VIEWPORT[0],
                    "height": VIEWPORT[1],
                    "deviceScaleFactor": 1,
                    "mobile": False,
                },
            )
            for state in states:
                # 换 query 强制整页重载：只改 hash 不会重跑 initState。
                await send(
                    "Page.navigate",
                    # freeze=1 把动画停在静态姿态，否则截图会落在不同帧，diff 不稳定。
                    {"url": f"http://127.0.0.1:{port}/index.html?freeze=1&p={state}#{state}"},
                )
                await asyncio.sleep(wait)
                shot = await send("Page.captureScreenshot", {"format": "png"})
                shots[state] = base64.b64decode(shot["data"])
    finally:
        proc.terminate()
        shutil.rmtree(profile, ignore_errors=True)
    return shots


def load_pixels(data: bytes) -> tuple[tuple[int, int], list[int]]:
    image = Image.open(__import__("io").BytesIO(data)).convert("RGB")
    return image.size, list(image.tobytes())


def diff_pixels(a: list[int], b: list[int], tol: int) -> tuple[int, int]:
    """返回 (超阈值像素数, 最大单通道差)。"""
    worst = 0
    over = 0
    for i in range(0, min(len(a), len(b)), 3):
        d = max(abs(a[i] - b[i]), abs(a[i + 1] - b[i + 1]), abs(a[i + 2] - b[i + 2]))
        if d > worst:
            worst = d
        if d > tol:
            over += 1
    return over, worst


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", default="build/web")
    parser.add_argument("--states", default=",".join(DEFAULT_STATES))
    parser.add_argument("--wait", type=float, default=7.0)
    parser.add_argument("--tolerance", type=int, default=0, help="允许的单通道最大差")
    parser.add_argument("--check", action="store_true", help="只比对，不覆盖基线")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()

    states = tuple(s.strip() for s in args.states.split(",") if s.strip())

    if not os.path.isdir(args.root):
        raise SystemExit(f"缺少构建产物 {args.root}")

    chrome = chrome_path()
    version = chrome_version(chrome)
    os.makedirs(BASELINE_DIR, exist_ok=True)

    server, port = start_server(args.root)
    try:
        shots = asyncio.run(capture(port, chrome, args.wait, states))
    finally:
        server.terminate()

    manifest: dict = {}
    if os.path.exists(MANIFEST):
        with open(MANIFEST, encoding="utf-8") as fh:
            manifest = json.load(fh)

    entries = manifest.get("states", {}) if isinstance(manifest.get("states"), dict) else {}
    drifted: list[dict] = []
    for state, data in shots.items():
        size, px = load_pixels(data)
        digest = hashlib.sha256(data).hexdigest()
        path = os.path.join(BASELINE_DIR, f"{state}.png")
        record = {
            "sha256": digest,
            "bytes": len(data),
            "width": size[0],
            "height": size[1],
        }
        if args.check:
            old = entries.get(state)
            if not old or not os.path.exists(path):
                drifted.append({"state": state, "reason": "baseline-missing"})
                continue
            with open(path, "rb") as fh:
                _, base_px = load_pixels(fh.read())
            # 尺寸不同直接判漂移，否则逐像素比对。
            if (old.get("width"), old.get("height")) != size:
                drifted.append({"state": state, "reason": "size", "old": [old.get("width"), old.get("height")], "new": list(size)})
                continue
            over, worst = diff_pixels(base_px, px, args.tolerance)
            if over:
                drifted.append({"state": state, "reason": "pixels", "over": over, "worst": worst})
            print(f"{state:12s} sha={digest[:12]} worstDelta={worst:3d} over={over}")
        else:
            with open(path, "wb") as fh:
                fh.write(data)
            entries[state] = record
            print(f"{state:12s} {size[0]}x{size[1]} bytes={len(data)} sha={digest[:12]}")

    result = {
        "schema": "amphoreus/pixel-baseline@2",
        "chromeVersion": version,
        "viewport": list(VIEWPORT),
        "tolerance": args.tolerance,
        "frozen": True,
        "states": entries,
        "diff": 0 if not drifted else max(d.get("over", 1) for d in drifted),
        "total": VIEWPORT[0] * VIEWPORT[1],
        "drifted": drifted,
    }
    if args.check:
        result["diff"] = 0 if not drifted else sum(d.get("over", VIEWPORT[0] * VIEWPORT[1]) for d in drifted)
        result["chromeVersion"] = version
        print(json.dumps({k: result[k] for k in ("chromeVersion", "diff", "total")}, ensure_ascii=False))
        if args.json:
            print(json.dumps(result, ensure_ascii=False))
        return 0 if not drifted else 1

    with open(MANIFEST, "w", encoding="utf-8") as fh:
        json.dump(result, fh, ensure_ascii=False, indent=1)
    print(f"baseline states={len(entries)} chrome={version} manifest={MANIFEST}")
    if args.json:
        print(json.dumps(result, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
