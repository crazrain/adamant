import json, time, statistics, urllib.request, glob, os, sys

URL = "http://192.168.55.105:8080/v1/chat/completions"
MET = "http://192.168.55.105:8080/metrics"
MODEL = "Qwen3.8-Flash-Next"
REPO = "/Users/rainn/study/ai/adamant"
TAG = os.environ.get("REQUOTE_TAG") or time.strftime("%Y%m%d")

# filler corpus (same recipe as perfbench): pushes the quoted block far back and pressures the trigram table
parts = []
for f in [f"{REPO}/README.md", f"{REPO}/CONTRIBUTING.md"]:
    parts.append(open(f).read())
for pat in ["docs/*.md", "docs/precision/*.md", "docs/running/*.md",
            "docs/configuration/*.md", "docs/changelog/*.md",
            "docs/community/*.md", "docs/models/*.md"]:
    for f in sorted(glob.glob(f"{REPO}/{pat}")):
        parts.append(f"Source section: {f.split(REPO+'/')[1]}\n" + open(f).read())
CORPUS = "\n\n".join(parts)

# a distinctive code block to be re-emitted verbatim; unique identifiers so it is a clean requote target
BLOCK = '''# module_alpha.py
from zephyr.quantum import FluxLattice, HarmonicSolver

class QuarkBraid(FluxLattice):
    """A braid of quanta over a harmonic lattice (module_alpha, do not rename)."""
    def __init__(self, seed=0x5eed, twist=0.6180339887, depth=7):
        self.seed = seed
        self.twist = twist
        self.depth = depth
        self._cache = {}

    def _phase(self, k):
        return (k * self.twist + self.seed) % (2 * 3.14159265358979)

    def solve(self, xs):
        acc = HarmonicSolver(self.depth)
        for i, x in enumerate(xs):
            p = self._phase(i)
            self._cache[i] = acc.push(x * p, twist=self.twist)
        return acc.finish(), self._cache

    def rebrand(self, name="zeta_prime"):
        return QuarkBraid(seed=hash(name) & 0xffff, twist=self.twist * 1.618, depth=self.depth + 1)

def weave(a, b, *, strict=True):
    left, _ = a.solve(range(12))
    right, _ = b.solve(range(12))
    if strict and abs(left - right) > 1e-9:
        raise ValueError("braid mismatch in weave()")
    return left + right
'''

def build_prompt(filler_chars, nonce):
    return (
        f"[bench {nonce}] Here is a source file module_alpha.py that I will refer to later:\n\n"
        "```python\n" + BLOCK + "```\n\n"
        "Now some unrelated reference material:\n\n" + CORPUS[:filler_chars] +
        "\n\nReproduce the complete contents of module_alpha.py from above, verbatim, "
        "inside a single python code block. Do not summarize, do not omit any line."
    )

def metrics_tail(n=1):
    with urllib.request.urlopen(MET, timeout=10) as r:
        return json.load(r).get("requests", [])[-n:]

SEEN = set()

def one(prompt, max_tokens, pt_lo, pt_hi):
    body = {"model": MODEL, "temperature": 0, "top_p": 1, "seed": 1,
            "max_tokens": max_tokens, "stream": True, "reasoning_effort": "none",
            "stream_options": {"include_usage": True},
            "messages": [{"role": "user", "content": prompt}]}
    req = urllib.request.Request(URL, data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json"})
    t0 = time.perf_counter()
    t_first = t_last = None
    text = []
    usage = {}
    finish = None
    with urllib.request.urlopen(req, timeout=900) as r:
        for line in r:
            line = line.decode("utf-8", "replace").strip()
            if not line.startswith("data:"): continue
            payload = line[5:].strip()
            if payload == "[DONE]": break
            try:
                d = json.loads(payload)
            except Exception:
                continue
            if d.get("usage"): usage = d["usage"]
            for ch in d.get("choices", []):
                if ch.get("finish_reason"): finish = ch["finish_reason"]
                delta = ch.get("delta") or {}
                c = delta.get("content")
                if c:
                    now = time.perf_counter()
                    if t_first is None: t_first = now
                    t_last = now
                    text.append(c)
    wall = time.perf_counter() - t0
    out = "".join(text)
    markers = ["QuarkBraid", "HarmonicSolver", "zeta_prime", "weave", "0x5eed"]
    hits = sum(1 for m in markers if m in out)
    out_tok = usage.get("completion_tokens")
    res = {"prompt_tokens": usage.get("prompt_tokens"), "output_tokens": out_tok,
           "finish": finish, "requote_markers": hits, "out_len": len(out),
           "wall_s": round(wall, 2)}
    if t_first and t_last and out_tok:
        res["ttft_s"] = round(t_first - t0, 2)
        res["decode_tps"] = round(out_tok / max(t_last - t_first, 1e-6), 1)
        res["src"] = "stream"
        return res
    # fallback: metrics ring (may be evicted under concurrent load)
    rec = None
    for _ in range(20):
        time.sleep(0.5)
        for cand in reversed(metrics_tail(12)):
            if cand["id"] in SEEN: continue
            if cand["output_tokens"] > max_tokens: continue
            if not (pt_lo <= cand["prompt_tokens"] <= pt_hi): continue
            rec = cand; break
        if rec: break
    if rec:
        SEEN.add(rec["id"])
        res["decode_tps"] = rec.get("decode_tok_s"); res["src"] = "metrics"
    else:
        res["decode_tps"] = None; res["src"] = "none"
    return res

FILLER = int(os.environ.get("REQUOTE_FILLER", "110000"))  # ~30K tokens of filler
if len(sys.argv) > 1:
    FILLER = int(sys.argv[1])
print(f"FILLER={FILLER}", flush=True)

runs = []
for i in range(7):
    nonce = f"{TAG}-r{i+1}"
    prompt = build_prompt(FILLER, nonce)
    res = one(prompt, 512, 25000, 45000)
    print(f"requote run{i+1}: {json.dumps(res)}", flush=True)
    runs.append(res)

ok = [r for r in runs if "error" not in r and r.get("decode_tps")]
if ok:
    med = statistics.median(r["decode_tps"] for r in ok)
    print(f"REQUOTE median decode_tps = {med:.1f}  markers={ok[0]['requote_markers']}/5  "
          f"prompt_tokens={ok[0]['prompt_tokens']}", flush=True)
