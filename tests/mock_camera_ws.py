#!/usr/bin/env python3
# Copyright (C) 2026 Artur-Fedjukevits
# Author: Artur-Fedjukevits
# SPDX-License-Identifier: GPL-3.0-or-later
"""Mock robot video stream: ws://0.0.0.0:9091, each frame is one binary JPEG 640×480 message, 15 fps, q80.
The path picks the camera: / = OAK-D (640×480), /eye_left and /eye_right (1280×960).
A slow client skips frames (each client has a queue of 1 frame).
  pip install 'websockets>=14' pillow;  python3 mock_camera_ws.py [--port 9091] [--fps 15]
"""
import argparse, asyncio, io, time, math
from PIL import Image, ImageDraw
import websockets

ap = argparse.ArgumentParser(); ap.add_argument("--port", type=int, default=9091); ap.add_argument("--fps", type=float, default=15)
ap.add_argument("--quality", type=int, default=80); a = ap.parse_args()
PATHS = {"": ("OAK-D Lite", 1), "eye_left": ("LEFT EYE", 2), "eye_right": ("RIGHT EYE", 2)}
clients = set()   # (queue, path)

def frame(n, path):
    name, scale = PATHS[path]
    im = Image.new("RGB", (640, 480), (30, 34, 40)); d = ImageDraw.Draw(im)
    for x in range(0, 640, 40): d.line([(x, 0), (x, 480)], fill=(60, 66, 76))
    for y in range(0, 480, 40): d.line([(0, y), (640, y)], fill=(60, 66, 76))
    t = n / a.fps; cx, cy = 320 + 200 * math.cos(t), 240 + 140 * math.sin(t)
    d.ellipse([cx - 40, cy - 40, cx + 40, cy + 40], fill=(230, 120, 40))
    d.text((12, 10), "MOCK %s  frame %d  %s" % (name, n, time.strftime("%H:%M:%S")), fill=(240, 240, 240))
    if scale != 1: im = im.resize((640 * scale, 480 * scale))
    b = io.BytesIO(); im.save(b, "JPEG", quality=a.quality); return b.getvalue()

async def handler(ws):
    path = ws.request.path.strip("/")
    if path not in PATHS:
        return await ws.close(1008, "unknown stream")
    q = asyncio.Queue(maxsize=1); clients.add((q, path))
    print("client +", ws.remote_address, "/" + path)
    try:
        while True:
            await ws.send(await q.get())
    except websockets.ConnectionClosed:
        pass
    finally:
        clients.discard((q, path)); print("client -", ws.remote_address)

async def producer():
    n = 0
    while True:
        t0 = time.monotonic(); n += 1
        data = {p: frame(n, p) for p in {p for _, p in clients}}
        for q, p in list(clients):
            if q.full():
                q.get_nowait()          # slow client: drop the old frame
            q.put_nowait(data[p])
        await asyncio.sleep(max(0, 1 / a.fps - (time.monotonic() - t0)))

async def main():
    async with websockets.serve(handler, "0.0.0.0", a.port, max_size=None, compression=None):
        print("mock camera on ws://0.0.0.0:%d" % a.port); await producer()

asyncio.run(main())
