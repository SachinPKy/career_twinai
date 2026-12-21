"""Loopback-only gateway for a temporary CareerTwin pilot."""
from collections import Counter
import asyncio
import time

import aiohttp
from aiohttp import web

SITE = "https://careertwinai.web.app"
ALLOWED = {SITE, "https://twin-brain-advisor.web.app"}
counts = Counter()
minute = 0


async def forward(req):
    global minute
    origin = req.headers.get("Origin", SITE)
    headers = {
        "Access-Control-Allow-Origin": origin,
        "Vary": "Origin",
        "Access-Control-Allow-Headers": "Authorization, Content-Type, Accept",
        "Access-Control-Allow-Methods": "GET, POST, PUT, PATCH, DELETE, OPTIONS",
        "Cache-Control": "no-store",
        "X-Content-Type-Options": "nosniff",
    }
    if origin not in ALLOWED or ".." in req.path or "\\" in req.path:
        raise web.HTTPForbidden()
    current = int(time.monotonic() // 60)
    if current != minute:
        counts.clear()
        minute = current
    ip = req.headers.get("CF-Connecting-IP", req.remote)
    counts[ip] += 1
    if counts[ip] > 240:
        return web.Response(status=429, headers=headers)
    if req.method == "OPTIONS":
        return web.Response(status=204, headers=headers)
    if req.method not in ("GET", "POST", "PUT", "PATCH", "DELETE"):
        return web.Response(status=405, headers=headers)
    if (req.method, req.path) != ("GET", "/api/health"):
        if not req.headers.get("Authorization", "").startswith("Bearer "):
            return web.Response(status=401, headers=headers)
    send = {k: req.headers[k] for k in ("Authorization", "Content-Type", "Accept") if k in req.headers}
    try:
        async with aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=100)) as client:
            async with client.request(req.method, "http://127.0.0.1:8000"+req.rel_url.raw_path_qs,
                                      data=await req.read(), headers=send, allow_redirects=False) as resp:
                for key in ("Content-Type", "Content-Disposition"):
                    if key in resp.headers:
                        headers[key] = resp.headers[key]
                return web.Response(status=resp.status, body=await resp.read(), headers=headers)
    except (aiohttp.ClientError, asyncio.TimeoutError):
        return web.Response(status=502, headers=headers)


if __name__ == "__main__":
    app = web.Application(client_max_size=26*1024*1024)
    app.router.add_route("*", "/api/{tail:.*}", forward)
    web.run_app(app, host="127.0.0.1", port=8787, access_log=None)
