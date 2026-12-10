#!/usr/bin/env python3
"""FOXFIRE compatibility front for the engine (OC-01, OC-07). Stdlib only. Listens where OmniRoute and Menagerie already connect (127.0.0.1:18081, exposed
to the OmniRoute tunnel by the existing socat unit) and forwards to `basalt serve` on a private port.
What it changes, and nothing else:
  - requests: a JSON body whose "model" is a legacy id (--legacy, default "inkling-2-mini") is forwarded with the engine's own id, so existing OmniRoute combos
    (`vllm/inkling-2-mini`) keep resolving. Responses always carry the engine's true model id (no response rewriting except GET /v1/models, below).
  - GET /v1/models: the engine's list plus one entry per legacy id (owned_by "foxfire-alias", `alias_of` = the engine's id) so syncs show both.
Readiness: GET /health, /api/health, /ready and /api/ready answer from the engine's model state, not from process liveness: 200 {"ready": true} once
  /v1/models reports status "loaded", otherwise 503 with Retry-After while the model loads or the engine is down (the engine itself answers /health 200 while loading, OC-01).
Tool permissions (opt-in per request, enforced before the engine sees the request): "foxfire_permissions": {"mode": "ask_only"} offers the model only the tools
  whose function definition carries "x-readonly": true; {"allow_tools": [names]} offers only those. The engine runs every tool call through its grammar, so a call
  to a tool that is not offered cannot be produced. The field is removed before forwarding. The engine executes no tools; the execution boundary itself is the
  client's (tools/ascend/tool_guard.py is the library for it).
What it measures, as metadata only (--telemetry FILE.jsonl, one row per request; no request or response text, no headers, no client address):
  ts, path, method, status, stream, requested_model, n_tools, max_tokens, bytes_in, bytes_out, ttfb_s, duration_s, outcome in {ok, upstream_error, client_cancel, timeout}.
Cancellation: a client that closes its connection makes the proxy close the upstream connection at once (the engine ends that request); counted as client_cancel.
One request per connection (Connection: close) keeps framing trivial; responses are relayed byte for byte, so SSE streaming is unbuffered."""
import argparse, asyncio, json, sys, time
ap = argparse.ArgumentParser()
ap.add_argument("--listen", default="127.0.0.1:18081"); ap.add_argument("--upstream", default="127.0.0.1:18083"); ap.add_argument("--engine-model", default="qwen4-35b-a3b")
ap.add_argument("--legacy", default="inkling-2-mini", help="comma list of model ids accepted as the engine's model"); ap.add_argument("--telemetry", default="")
ap.add_argument("--max-body-mib", type=int, default=256)
A = ap.parse_args() if __name__ == "__main__" else None
def hp(s): h, p = s.rsplit(":", 1); return h, int(p)
async def read_head(r):
    raw = await r.readuntil(b"\r\n\r\n")
    lines = raw.decode("latin-1").split("\r\n"); req = lines[0]; hdr = {}
    for l in lines[1:]:
        if ":" in l: k, v = l.split(":", 1); hdr[k.strip().lower()] = v.strip()
    return req, hdr, lines[1:-2]
async def read_body(r, hdr, limit):
    if "chunked" in hdr.get("transfer-encoding", "").lower():
        out = b""
        while True:
            n = int((await r.readline()).split(b";")[0].strip() or b"0", 16)
            if n == 0:
                while (await r.readline()).strip(): pass
                return out
            out += await r.readexactly(n); await r.readexactly(2)
            if len(out) > limit: raise ValueError("body too large")
    n = int(hdr.get("content-length", "0") or 0)
    if n > limit: raise ValueError("body too large")
    return await r.readexactly(n) if n else b""
def rewrite(body, legacy, engine_model):
    """returns (new_body, meta) ; only JSON objects are looked at, anything else passes unchanged"""
    meta = {"stream": None, "requested_model": None, "n_tools": 0, "max_tokens": None}
    try: j = json.loads(body)
    except Exception: return body, meta
    if not isinstance(j, dict): return body, meta
    meta.update(stream=bool(j.get("stream")), requested_model=j.get("model") if isinstance(j.get("model"), str) else None,
                n_tools=len(j.get("tools") or []) if isinstance(j.get("tools"), list) else 0, max_tokens=j.get("max_tokens") or j.get("max_completion_tokens"))
    changed = False
    if isinstance(j.get("model"), str) and j["model"] in legacy:
        j["model"] = engine_model; changed = True
    perm = j.pop("foxfire_permissions", None)
    if perm is not None:
        changed = True; tools = j.get("tools") if isinstance(j.get("tools"), list) else []
        name = lambda t: (t.get("function") or {}).get("name") if isinstance(t, dict) else None
        if isinstance(perm, dict) and isinstance(perm.get("allow_tools"), list):
            keep = [t for t in tools if name(t) in set(perm["allow_tools"])]
        elif isinstance(perm, dict) and perm.get("mode") == "ask_only":
            keep = [t for t in tools if isinstance(t, dict) and (t.get("function") or {}).get("x-readonly") is True]
        else:
            keep = tools
        meta["tools_withheld"] = len(tools) - len(keep)
        if keep: j["tools"] = keep
        else: j.pop("tools", None); j.pop("tool_choice", None)
    if changed: body = json.dumps(j, separators=(",", ":")).encode()
    return body, meta
def patch_models(body, legacy, engine_model):
    try:
        j = json.loads(body); data = j.get("data")
        if not isinstance(data, list): return body
        base = next((m for m in data if m.get("id") == engine_model), data[0] if data else None)
        if base is None: return body
        for lid in legacy:
            if not any(m.get("id") == lid for m in data):
                m = dict(base); m.update(id=lid, owned_by="foxfire-alias", alias_of=engine_model); data.append(m)
        return json.dumps(j).encode()
    except Exception: return body
async def model_ready():
    try:
        r, w = await asyncio.wait_for(asyncio.open_connection(*hp(A.upstream)), 3)
        w.write(b"GET /v1/models HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n"); await w.drain()
        raw = await asyncio.wait_for(r.read(-1), 5); w.close()
        j = json.loads(raw.partition(b"\r\n\r\n")[2] or b"{}"); st = ((j.get("data") or [{}])[0].get("status") or {}).get("value")
        return st == "loaded", st
    except Exception as e:
        return False, type(e).__name__
async def handle(cr, cw):
    t0 = time.monotonic(); row = {"ts": round(time.time(), 1), "path": None, "method": None, "status": None, "stream": None, "requested_model": None, "n_tools": 0, "max_tokens": None,
                                  "bytes_in": 0, "bytes_out": 0, "ttfb_s": None, "duration_s": None, "outcome": "ok"}
    ur = uw = None
    try:
        req, hdr, rest = await asyncio.wait_for(read_head(cr), 60)
        method, path, _ = req.split(" ", 2); row.update(method=method, path=path.split("?")[0])
        body = await read_body(cr, hdr, A.max_body_mib << 20); row["bytes_in"] = len(body)
        meta = {}
        if body and method == "POST": body, meta = rewrite(body, A.legacy_set, A.engine_model)
        row.update({k: v for k, v in meta.items()})
        heads = [req] + [l for l in rest if l.split(":", 1)[0].strip().lower() not in ("content-length", "connection", "transfer-encoding", "expect")]
        heads += [f"Content-Length: {len(body)}", "Connection: close"]
        if method == "GET" and row["path"] in ("/health", "/api/health", "/ready", "/api/ready"):
            ok, detail = await model_ready()
            b = json.dumps({"status": "ok" if ok else "loading", "ready": ok, "detail": detail}).encode()
            cw.write(("HTTP/1.1 %s\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n%s\r\n" % ("200 OK" if ok else "503 Service Unavailable", len(b), "" if ok else "Retry-After: 2\r\n")).encode() + b)
            await cw.drain(); row.update(status=200 if ok else 503, bytes_out=len(b)); return
        ur, uw = await asyncio.open_connection(*hp(A.upstream))
        uw.write(("\r\n".join(heads) + "\r\n\r\n").encode("latin-1") + body); await uw.drain()
        is_models = method == "GET" and row["path"] in ("/v1/models", "/models")
        gone = asyncio.ensure_future(cr.read())   # resolves when the client closes (or sends more, which we ignore)
        first = True; buf = b""
        while True:
            rd = asyncio.ensure_future(ur.read(65536))
            done, _ = await asyncio.wait({rd, gone}, return_when=asyncio.FIRST_COMPLETED)
            if gone in done and rd not in done:
                rd.cancel(); row["outcome"] = "client_cancel"; break
            chunk = rd.result()
            if not chunk: break
            if first:
                row["ttfb_s"] = round(time.monotonic() - t0, 3); first = False
                try: row["status"] = int(chunk.split(b" ", 2)[1])
                except Exception: pass
            if is_models: buf += chunk; continue
            cw.write(chunk); row["bytes_out"] += len(chunk); await cw.drain()
        if is_models and row["outcome"] == "ok":
            head, _, b = buf.partition(b"\r\n\r\n"); b2 = patch_models(b, A.legacy_set, A.engine_model)
            lines = [l for l in head.split(b"\r\n") if not l.lower().startswith(b"content-length") and not l.lower().startswith(b"transfer-encoding")]
            out = b"\r\n".join(lines + [b"Content-Length: " + str(len(b2)).encode()]) + b"\r\n\r\n" + b2
            cw.write(out); row["bytes_out"] = len(out); await cw.drain()
        if row["status"] is not None and row["status"] >= 500 and row["outcome"] == "ok": row["outcome"] = "upstream_error"
    except (ConnectionError, asyncio.IncompleteReadError):
        row["outcome"] = "client_cancel" if row["outcome"] == "ok" else row["outcome"]
    except asyncio.TimeoutError:
        row["outcome"] = "timeout"
    except Exception as e:
        row["outcome"] = "upstream_error"; row["error"] = type(e).__name__
        try: cw.write(b"HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"); await cw.drain()
        except Exception: pass
    finally:
        row["duration_s"] = round(time.monotonic() - t0, 3)
        for w in (uw, cw):
            try:
                if w: w.close()
            except Exception: pass
        if A.telemetry and row["path"]:
            try:
                with open(A.telemetry, "a") as f: f.write(json.dumps(row) + "\n")
            except Exception: pass
async def main():
    A.legacy_set = {x for x in A.legacy.split(",") if x}
    srv = await asyncio.start_server(handle, *hp(A.listen), limit=1 << 20)
    print("compat proxy", A.listen, "->", A.upstream, "legacy", sorted(A.legacy_set), flush=True)
    async with srv: await srv.serve_forever()
if __name__ == "__main__":
    asyncio.run(main())
