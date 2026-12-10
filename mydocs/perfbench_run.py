#!/usr/bin/env python3
# perfbench_run.py -- one-shot prefill/chat-decode/agent-decode bench against the running server.
# Usage: python3 mydocs/perfbench_run.py <tag>     (e.g. c5, c1)
# Run it while NOTHING else uses the server (do not message the agent during the ~3 min run).
# Writes a clean report to .tmp/perfbench-<tag>.md and prints it. Send that file (or its output) back.
import json, time, statistics, urllib.request, glob, os, sys

URL = "http://192.168.55.105:8080/v1/chat/completions"
MET = "http://192.168.55.105:8080/metrics"
MODEL = "Qwen3.8-Flash-Next"
REPO = "/Users/rainn/study/ai/adamant"
TAG = sys.argv[1] if len(sys.argv) > 1 else (os.environ.get("PERFBENCH_TAG") or time.strftime("%Y%m%d"))

# corpus: repo docs, same recipe as the perf-bench skill / docs/benchmarks/strata-comparison.md
parts = []
for f in [f"{REPO}/README.md", f"{REPO}/CONTRIBUTING.md"]:
    parts.append(open(f).read())
for pat in ["docs/*.md", "docs/precision/*.md", "docs/running/*.md",
            "docs/configuration/*.md", "docs/changelog/*.md",
            "docs/community/*.md", "docs/models/*.md"]:
    for f in sorted(glob.glob(f"{REPO}/{pat}")):
        parts.append(f"Source section: {f.split(REPO + '/')[1]}\n" + open(f).read())
CORPUS = "\n\n".join(parts)
CHARS = {4000: 14683, 16000: 58700, 32000: 117400}  # token targets; actual prompt_tokens printed per run
assert len(CORPUS) >= CHARS[32000], f"corpus too short: {len(CORPUS)}"
TASK = "Summarize the main technical ideas and caveats in this material in a concise, coherent explanation."

SEEN = set()

def metrics_tail(n=12):
    with urllib.request.urlopen(MET, timeout=10) as r:
        return json.load(r).get("requests", [])[-n:]

def one(prompt, max_tokens, expect_pt=None):
    body = {"model": MODEL, "temperature": 0, "top_p": 1, "seed": 1,
            "max_tokens": max_tokens, "stream": True, "reasoning_effort": "none",
            "messages": [{"role": "user", "content": prompt}]}
    req = urllib.request.Request(URL, data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json"})
    t0 = time.perf_counter()
    with urllib.request.urlopen(req, timeout=900) as r:
        for _ in r:
            pass
    wall = time.perf_counter() - t0
    rec = None
    for _ in range(40):  # the record lands shortly after the stream ends
        time.sleep(0.5)
        for cand in reversed(metrics_tail(12)):
            if cand["id"] in SEEN:
                continue
            if cand["output_tokens"] > max_tokens:
                continue
            if expect_pt and not (expect_pt * 0.3 <= cand["prompt_tokens"] <= expect_pt * 2.0):
                continue
            rec = cand
            break
        if rec:
            break
    if rec is None:
        return {"error": "metrics record not found (server busy? re-run while idle)"}
    SEEN.add(rec["id"])
    pt = rec["prompt_tokens"]
    pp = pt / rec["prompt_ms"] * 1000.0 if rec.get("prompt_ms") else 0.0
    return {"id": rec["id"], "prompt_tokens": pt, "output_tokens": rec["output_tokens"],
            "reused": rec["reused"], "reasoning_tokens": rec.get("reasoning_tokens", 0),
            "finish": rec["finish"], "prefill_tps": round(pp),
            "decode_tps": rec.get("decode_tok_s"), "ttft_s": rec.get("ttft_s"),
            "hit_rate": rec.get("hit_rate"), "wall_s": round(wall, 2)}

def case(depth, nonce, max_tokens=512):
    corpus = CORPUS[:CHARS[depth]] if depth in CHARS else ""
    return one(f"Benchmark case {nonce}. {TASK}\n\n{corpus}", max_tokens, expect_pt=depth)

ITEMS = [
    ("prefill_4k",   lambda n: case(4000, n, 1)),
    ("prefill_16k",  lambda n: case(16000, n, 1)),
    ("prefill_32k",  lambda n: case(32000, n, 1)),
    ("chat_decode",  lambda n: one(f"Benchmark case {n}. Explain TCP vs UDP in detail.", 512, expect_pt=70)),
    ("agent_decode", lambda n: case(32000, n, 512)),
]

print(f"# perfbench tag={TAG} @ {time.strftime('%Y-%m-%d %H:%M:%S')}", flush=True)
one("Warm-up. Say OK.", 8, expect_pt=30)  # load/warm-up, excluded

out = []
for name, mk in ITEMS:
    runs = []
    for i in range(3):
        nonce = f"pb-{TAG}-{name}-r{i + 1}"
        try:
            res = mk(nonce)
        except Exception as e:
            res = {"error": str(e)[:120]}
        runs.append(res)
        print(f"{name} run{i + 1}: {json.dumps(res)}", flush=True)
    ok = [r for r in runs if "error" not in r]
    med = {}
    if ok:
        for k in ("prefill_tps", "decode_tps"):
            vals = [r[k] for r in ok if r.get(k)]
            if vals:
                med[k] = {"median": round(statistics.median(vals), 1), "min": min(vals), "max": max(vals)}
        med["reused"] = [r["reused"] for r in ok]
        med["reasoning"] = [r["reasoning_tokens"] for r in ok]
        med["prompt_tokens"] = [r["prompt_tokens"] for r in ok]
    out.append({"item": name, "runs": runs, "median": med})

def cell(med, key):
    d = med.get(key)
    return f"{d['median']:,} ({d['min']:,}–{d['max']:,})" if d else "—"

lines = [f"# perfbench {TAG} @ {time.strftime('%Y-%m-%d %H:%M:%S')}", "",
         "| item | prefill t/s (median min–max) | decode t/s (median min–max) | reused | reasoning |",
         "|---|---|---|---|---|"]
dirty = False
for o in out:
    m = o["median"]
    reused = m.get("reused", []); reasoning = m.get("reasoning", [])
    if any(v for v in reused) or any(v for v in reasoning):
        dirty = True
    lines.append(f"| {o['item']} | {cell(m, 'prefill_tps')} | {cell(m, 'decode_tps')} "
                 f"| {reused} | {reasoning} |")
report = "\n".join(lines)
if dirty:
    report += "\n\nWARNING: some runs had reused>0 or reasoning>0 -> server was not idle or cache hit; re-run while idle.\n"
else:
    report += "\n\nAll valid runs: reused 0, reasoning 0.\n"

outpath = f"{REPO}/.tmp/perfbench-{TAG}.md"
with open(outpath, "w") as fh:
    fh.write(report + "\nRAW " + json.dumps(out) + "\n")
print("\n" + report)
print(f"\nsaved -> {outpath}", flush=True)
