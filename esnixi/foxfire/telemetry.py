#!/usr/bin/env python3
"""OC-07: privacy-preserving workload telemetry from the FOXFIRE service's own log lines. No request text, no response text, no hashes of either, no client
identity: only what `basalt serve` already prints per finished request and per live tick.
  telemetry.py follow UNIT OUT.jsonl      follow `journalctl -u UNIT -o cat` (new lines only) and append one JSON row per finished request
  telemetry.py parse FILE OUT.jsonl       the same from a saved log (for tests and replay of ASCEND logs)
  telemetry.py summary OUT.jsonl          prompt/output length quantiles, prefix reuse, concurrency, acceptance, end reasons, TTFT
Row: {ts, slot, pp (prompt tokens), cached (prompt tokens reused from a cache), prefill_s, prefill_tok_s, tg (generated), tok_s, acc (percent, drafted rounds only),
dl (committed tokens per window), ttft_s, end, active (sessions seen in the last `live |` line), class}.
class is derived from shape only: "tool" when the request ended with tool calls, "long-prompt" above 32K prompt tokens, "short-answer" under 64 tokens, else "generation"."""
import json, re, subprocess, sys, time, statistics, pathlib
DONE = re.compile(r"\[server\]\s+s(\d+)\s+done\s+pp=(\d+)/(\d+)c(?:\s+([\d.]+)s)?(?:\s+(\d+)t/s)?\s+tg=(\d+)(?:\s+([\d.]+)t/s)?(?:\s+acc=(\d+)%)?(?:\s+dl=([\d.]+))?(?:\s+ttft=([\d.]+)s)?\s+end=(\S+)")
LIVE = re.compile(r"\[server\]\s+live\s+\|(.*)\|\s+total")
def classify(pp, tg, end):
    if end == "tool_calls": return "tool"
    if end in ("error", "cancelled"): return end
    if pp > 32768: return "long-prompt"
    if tg < 64: return "short-answer"
    return "generation"
def parse_line(line, state):
    m = LIVE.search(line)
    if m:
        state["active"] = len(re.findall(r"\bs\d+\b", m.group(1)))
        return None
    m = DONE.search(line)
    if not m: return None
    slot, pp, cached, pre_s, pre_rate, tg, rate, acc, dl, ttft, end = m.groups()
    pp, cached, tg = int(pp), int(cached), int(tg)
    return {"ts": round(time.time(), 1), "slot": int(slot), "pp": pp, "cached": cached, "prefill_s": float(pre_s) if pre_s else None, "prefill_tok_s": int(pre_rate) if pre_rate else None,
            "tg": tg, "tok_s": float(rate) if rate else None, "acc": int(acc) if acc else None, "dl": float(dl) if dl else None, "ttft_s": float(ttft) if ttft else None, "end": end,
            "active": state.get("active"), "class": classify(pp, tg, end)}
def q(xs, p):
    xs = sorted(xs)
    return xs[min(len(xs) - 1, int(p * (len(xs) - 1) + 0.5))] if xs else None
def summary(path):
    rows = [json.loads(l) for l in pathlib.Path(path).read_text().splitlines() if l.strip()]
    if not rows: return {"requests": 0}
    pp = [r["pp"] for r in rows]; tg = [r["tg"] for r in rows]
    spec = [r for r in rows if r["acc"] is not None]
    ends = {}
    for r in rows: ends[r["end"]] = ends.get(r["end"], 0) + 1
    classes = {}
    for r in rows: classes[r["class"]] = classes.get(r["class"], 0) + 1
    return {"requests": len(rows), "prompt_tokens": {p: q(pp, v) for p, v in (("p50", .5), ("p90", .9), ("p99", .99), ("max", 1))},
            "output_tokens": {p: q(tg, v) for p, v in (("p50", .5), ("p90", .9), ("p99", .99), ("max", 1))},
            "prefix_reuse_fraction": round(sum(r["cached"] for r in rows) / max(1, sum(pp)), 4), "requests_with_reuse": sum(1 for r in rows if r["cached"] > 0),
            "classes": classes, "end_reasons": ends, "active_sessions_at_finish": {str(k): sum(1 for r in rows if r["active"] == k) for k in sorted({r["active"] for r in rows if r["active"] is not None})},
            "ttft_s": {p: q([r["ttft_s"] for r in rows if r["ttft_s"] is not None], v) for p, v in (("p50", .5), ("p95", .95), ("p99", .99))},
            "decode_tok_s": {p: q([r["tok_s"] for r in rows if r["tok_s"]], v) for p, v in (("p50", .5), ("p10", .1))},
            "spec": {"requests": len(spec), "acc_pct_weighted": round(sum(r["tg"] * r["acc"] for r in spec) / max(1, sum(r["tg"] for r in spec)), 1) if spec else None,
                     "tokens_per_window_weighted": round(sum(r["tg"] * r["dl"] for r in spec if r["dl"]) / max(1, sum(r["tg"] for r in spec if r["dl"])), 2) if spec else None}}
def main(argv):
    if len(argv) >= 3 and argv[0] == "parse":
        st = {}; n = 0
        with open(argv[2], "a") as out:
            for line in open(argv[1], errors="replace"):
                r = parse_line(line, st)
                if r: out.write(json.dumps(r) + "\n"); n += 1
        print(n, "rows"); return 0
    if len(argv) >= 3 and argv[0] == "follow":
        st = {}
        p = subprocess.Popen(["journalctl", "-u", argv[1], "-o", "cat", "-f", "-n", "0", "--no-pager"], stdout=subprocess.PIPE, text=True, bufsize=1)
        with open(argv[2], "a", buffering=1) as out:
            for line in p.stdout:
                r = parse_line(line, st)
                if r: out.write(json.dumps(r) + "\n")
        return 0
    if len(argv) >= 2 and argv[0] == "summary":
        print(json.dumps(summary(argv[1]), indent=1)); return 0
    print(__doc__); return 2
if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
