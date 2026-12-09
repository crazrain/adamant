import json, time, statistics, urllib.request, glob, random

REPO = "/Users/rainn/study/ai/adamant"
import os
URL = os.environ.get("PERFBENCH_URL") or "http://192.168.55.105:8080/v1/chat/completions"
MET = os.environ.get("PERFBENCH_MET") or "http://192.168.55.105:8080/metrics"
MODEL = os.environ.get("PERFBENCH_MODEL") or "Qwen3.8-Flash-Next"  # the served model's id; /v1/models lists it
TAG = os.environ.get("PERFBENCH_TAG") or time.strftime("%Y%m%d")  # cache-invalidating run tag: date+condition

# corpus: repo docs, same recipe as docs/benchmarks/strata-comparison.md
parts = []
for f in [f"{REPO}/README.md", f"{REPO}/CONTRIBUTING.md"]:
    parts.append(open(f).read())
for pat in ["docs/*.md", "docs/precision/*.md", "docs/running/*.md",
            "docs/configuration/*.md", "docs/changelog/*.md",
            "docs/community/*.md", "docs/models/*.md"]:
    for f in sorted(glob.glob(f"{REPO}/{pat}")):
        parts.append(f"Source section: {f.split(REPO+'/')[1]}\n" + open(f).read())
CORPUS = "\n\n".join(parts)
CHARS = {4000: 14683, 16000: 58700, 32000: 117400}  # 4K=14,683ch per the doc; scaled linearly
assert len(CORPUS) >= CHARS[32000], f"corpus too short: {len(CORPUS)}"

TASKS = {"prose": "Summarize the main technical ideas and caveats in this material in a concise, coherent explanation."}

def metrics_tail(n=1):
    with urllib.request.urlopen(MET, timeout=10) as r:
        return json.load(r).get("requests", [])[-n:]

SEEN = set()

def one(prompt, max_tokens, expect_pt=None):
    body = {"model": MODEL, "temperature": 0, "top_p": 1, "seed": 1,
            "max_tokens": max_tokens, "stream": True, "reasoning_effort": "none",
            "messages": [{"role": "user", "content": prompt}]}
    req = urllib.request.Request(URL, data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json"})
    t0 = time.perf_counter()
    with urllib.request.urlopen(req, timeout=900) as r:
        for _ in r: pass
    wall = time.perf_counter() - t0
    rec = None
    for _ in range(40):  # the record lands shortly after the stream ends
        time.sleep(0.5)
        for cand in reversed(metrics_tail(12)):
            if cand["id"] in SEEN: continue
            if cand["output_tokens"] > max_tokens: continue
            if expect_pt and not (expect_pt * 0.3 <= cand["prompt_tokens"] <= expect_pt * 2.0): continue
            rec = cand
            break
        if rec: break
    if rec is None:
        return {"error": "metrics record not found"}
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
    prompt = f"Benchmark case {nonce}. {TASKS['prose']}\n\n{corpus}"
    return one(prompt, max_tokens, expect_pt=depth)

# load/warm-up request, excluded (per the doc's method)
print("warmup:", json.dumps(one("Warm-up. Say OK.", 8, expect_pt=30)), flush=True)

ITEMS = [
    ("prefill_4k",   lambda n: case(4000, n, 1)),
    ("prefill_16k",  lambda n: case(16000, n, 1)),
    ("prefill_32k",  lambda n: case(32000, n, 1)),
    ("chat_decode",  lambda n: one(f"Benchmark case {n}. Explain TCP vs UDP in detail.", 512, expect_pt=70)),
    ("agent_decode", lambda n: case(32000, n, 512)),
]

out = []
for name, mk in ITEMS:
    runs = []
    for i in range(3):
        nonce = f"nonce-{TAG}-adamant-{name}-r{i+1}"
        try:
            res = mk(nonce)
        except Exception as e:
            res = {"error": str(e)[:120]}
        runs.append(res)
        print(f"{name} run{i+1}: {json.dumps(res)}", flush=True)
    ok = [r for r in runs if "error" not in r]
    med = {}
    if ok:
        for k in ("prefill_tps", "decode_tps"):
            vals = [r[k] for r in ok if r.get(k)]
            if vals: med[k] = {"median": round(statistics.median(vals), 1),
                               "min": min(vals), "max": max(vals)}
        med["reused"] = [r["reused"] for r in ok]
        med["reasoning"] = [r["reasoning_tokens"] for r in ok]
    out.append({"item": name, "runs": runs, "median": med})
print("JSON " + json.dumps(out))
