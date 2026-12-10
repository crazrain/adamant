#!/usr/bin/env python
"""Live prefill/decode measurement against a running basalt server.

No restart, no GPU takeover: it sends real requests to the OpenAI endpoint and reads the
engine's own accounting back from /metrics, so the rates are the engine's numbers rather
than a client-side guess.

  python mydocs/live_bench.py                      # quick: 4k + 16k prefill, 256 decode
  python mydocs/live_bench.py --sizes 4096,16384,65536 --decode 512 --reps 2
  python mydocs/live_bench.py --dry-run            # show the plan, send nothing

Each prompt starts with a random nonce so the prompt cache cannot reuse it: that makes
`prompt_tokens` the real read count. `reused` is printed anyway, so a warm run is visible.
"""

import argparse
import csv
import json
import os
import random
import statistics
import sys
import time
import urllib.error
import urllib.request

FIELDS = ("time", "group", "quant", "target", "out", "output_tokens", "prompt_tokens", "reused",
        "read", "prompt_ms", "prefill_tok_s", "ttft_s", "decode_tok_s", "client_tok_s",
        "hit_rate", "reasoning_tokens", "draft_len", "drafts_accepted", "drafts_offered",
        "pcie_share", "ssd_share", "finish", "id", "wall_s", "kv_resident",
        "expert_slots", "arena_mib", "sys_free_mib", "sys_total_mib")

ENGINE_KEYS = ("quant", "kv", "kv_resident", "context", "expert_slots", "expert_cache_mib",
               "vram_free_mib", "arena_mib", "spec")

WORDS = ("alpha bravo charlie delta echo foxtrot golf hotel india juliet kilo lima mike "
         "novel oscar papa quebec romeo sierra tango uniform victor whiskey xray yankee "
         "zulu one two three four five six seven eight nine zero").split()


def sysmem():
    """시스템 물리 RAM (MB): kv-resident는 KV를 pinned RAM에 올리므로 같이 본다."""
    try:
        import ctypes

        class STAT(ctypes.Structure):
            _fields_ = [("dwLength", ctypes.c_uint32), ("dwMemoryLoad", ctypes.c_uint32)] + [
                (n, ctypes.c_uint64) for n in ("ullTotalPhys", "ullAvailPhys", "ullTotalPageFile",
                                               "ullAvailPageFile", "ullTotalVirtual", "ullAvailVirtual",
                                               "ullAvailExtendedVirtual")]

        s = STAT()
        s.dwLength = ctypes.sizeof(STAT)
        if not ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(s)):
            return None, None
        return s.ullAvailPhys >> 20, s.ullTotalPhys >> 20
    except Exception:
        return None, None


def nonce():
    return "%08x" % random.getrandbits(32)


def post(url, path, body, timeout):
    req = urllib.request.Request(url + path, data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json"})
    return urllib.request.urlopen(req, timeout=timeout)


def metrics(url, timeout):
    with urllib.request.urlopen(url + "/metrics", timeout=timeout) as r:
        d = json.load(r)
    return (d.get("engine") or {}), (d.get("requests") or [])


def stream_once(url, model, messages, max_tokens, thinking, timeout):
    """One streaming request. Returns (ttft_s, wall_s, chunks, text) or raises."""
    body = {"model": model, "max_tokens": max_tokens, "temperature": 0,
            "stream": True, "messages": messages}
    if not thinking:
        body["chat_template_kwargs"] = {"enable_thinking": False}
    t0 = time.perf_counter()
    ttft = None
    chunks = 0
    text = ""
    with post(url, "/v1/chat/completions", body, timeout) as r:
        for raw in r:
            line = raw.decode("utf-8", "replace").strip()
            if not line.startswith("data:"):
                continue
            payload = line[5:].strip()
            if payload == "[DONE]":
                break
            try:
                d = json.loads(payload)
            except json.JSONDecodeError:
                continue
            delta = (d.get("choices") or [{}])[0].get("delta") or {}
            piece = delta.get("content") or delta.get("reasoning_content") or ""
            if piece:
                if ttft is None:
                    ttft = time.perf_counter() - t0
                chunks += 1
                text += piece
    return (ttft if ttft is not None else time.perf_counter() - t0), time.perf_counter() - t0, chunks, text


def match_record(before, after, want_out):
    """The engine record for our request: newest id that appeared, closest output length."""
    seen = {r.get("id") for r in before}
    fresh = [r for r in after if r.get("id") not in seen]
    if not fresh:
        return None
    if len(fresh) == 1:
        return fresh[0]
    return min(fresh, key=lambda r: abs((r.get("output_tokens") or 0) - want_out))


def num(x, default=0.0):
    return float(x) if isinstance(x, (int, float)) else default


def main():
    ap = argparse.ArgumentParser(description="measure prefill and decode on a live basalt server")
    ap.add_argument("--url", default="http://127.0.0.1:8080")
    ap.add_argument("--model", default="Qwen3.8-Flash-Next")
    ap.add_argument("--sizes", default="4096,16384", help="prompt token targets, comma separated")
    ap.add_argument("--decode", type=int, default=256, help="output tokens per request")
    ap.add_argument("--reps", type=int, default=1, help="repetitions per size")
    ap.add_argument("--thinking", action="store_true", help="keep reasoning on (default: off)")
    ap.add_argument("--timeout", type=float, default=600.0)
    ap.add_argument("--gap", type=float, default=1.0, help="seconds between requests")
    ap.add_argument("--csv", default=os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                  "live-bench.csv"))
    ap.add_argument("--report", default=os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                  "live-bench.md"), help="markdown report, appended")
    ap.add_argument("--label", default="", help="tag this run in the report (e.g. kv-resident=0)")
    ap.add_argument("--prefix", default="0", help="chain prefix in tokens, or \"auto\" = the biggest "
                    "prompt_tokens the engine has seen (rounded up to 8k); \"auto+N\"/\"auto-N\" offsets. "
                    "Our own bench requests land in that ring buffer too, so run \"auto\" before any big "
                    "run, or pass a number")
    ap.add_argument("--chain", type=int, default=3, help="warm requests in chain mode (default 3)")
    ap.add_argument("--corpus", default="",
                    help="use a real text file as the chain prefix instead of random words - "
                         "real prose routes to the experts your chat actually uses")
    ap.add_argument("--ask", default="\nWrite a detailed report on the text above, section by section, at least 700 words.")
    ap.add_argument("--ask2", default="\nContinue: another 500 words on what you left out.")
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()

    sizes = [int(s) for s in a.sizes.split(",") if s.strip()]
    q, q2 = a.ask, a.ask2
    jobs, groups = [], []
    if str(a.prefix).lower().startswith("auto"):
        off = str(a.prefix).lower()[4:].strip()
        delta = int(off) if off[:1] in ("+", "-") else 0
        _, reqs = metrics(a.url, 10)
        seen = [int(r.get("prompt_tokens") or 0) for r in reqs]
        live = max(seen) if seen else 0
        a.prefix = max(8192, ((live + delta + 8191) // 8192) * 8192)
        print(f"auto: 엔진이 본 최대 prompt_tokens={live} -> prefix={a.prefix}")
    else:
        a.prefix = int(a.prefix)
    if a.prefix:
        if a.corpus:
            raw = open(a.corpus, encoding="utf-8", errors="replace").read()
            need = int(a.prefix * 3.2)  # 문서/코드 corpus는 약 3.2 chars/token (4면 30% 오버)
            prefix = (raw * (need // max(len(raw), 1) + 1))[:need]
        else:
            prefix = " ".join(random.choice(WORDS) for _ in range(max(8, int(a.prefix / 1.35))))
        # reuse는 "같은 대화"가 다시 들어와야 걸린다(공유 접두사만으로는 0). 그래서
        # 체인 모드는 실제로 대화가 자라도록 만든다: assistant 응답을 붙여 다시 보낸다.
        wanted = [(f"cold {a.prefix}", f"[{nonce()}] {prefix}{q}")] + [
            (f"warm {a.prefix}", f"[{nonce()}] {q2}") for _ in range(a.chain)]
        for g, tail in wanted:
            if g not in groups:
                groups.append(g)
            jobs.append(("chain" if g.startswith("warm") else "single", g, a.prefix, a.decode,
                         tail if g.startswith("warm") else f"[{nonce()}] {prefix}{q}"))
    else:
        for sz in sizes:
            groups.append(str(sz))
            for rep_i in range(a.reps):
                words = " ".join(random.choice(WORDS) for _ in range(max(8, int(sz / 1.35))))
                jobs.append(("single", str(sz), sz, a.decode, f"[{nonce()}] {words}{q}"))
    print(f"target {a.url}  model {a.model}  thinking {'on' if a.thinking else 'off'}")
    print(f"plan: {len(jobs)} requests -> " + ", ".join(f"{g} in {t_}/{d} out"
                                                        for _, g, t_, d, _ in jobs))

    free0, total0 = sysmem()
    eng, reqs = metrics(a.url, 10)
    print("engine: " + "  ".join(f"{k}={eng.get(k)}" for k in ENGINE_KEYS if k in eng))
    if free0:
        print(f"system ram: {free0} MiB free / {total0} MiB total")
    if a.dry_run:
        print("dry run: nothing sent")
        return 0

    rows, fails = [], 0
    conv = []
    for i, (kind, group, target, dec, tail) in enumerate(jobs, 1):
        if kind == "chain" and conv:
            msgs = conv + [{"role": "user", "content": tail}]
        else:
            msgs = [{"role": "user", "content": tail}]
        _, before = metrics(a.url, 10)
        try:
            ttft, wall, chunks, text = stream_once(a.url, a.model, msgs, dec, a.thinking, a.timeout)
            conv = msgs + [{"role": "assistant", "content": text}]
        except urllib.error.HTTPError as e:
            print(f"  [{i}] {group}: HTTP {e.code} {e.read()[:120].decode('utf8', 'replace')}")
            fails += 1
            continue
        except Exception as e:
            print(f"  [{i}] {group}: {type(e).__name__}: {e}")
            fails += 1
            continue
        time.sleep(a.gap)
        _, after = metrics(a.url, 10)
        rec = match_record(before, after, dec) or {}
        pt = int(num(rec.get("prompt_tokens")))
        reused = int(num(rec.get("reused")))
        read = max(pt - reused, 0)
        pms = num(rec.get("prompt_ms"))
        pp = read / (pms / 1000.0) if pms > 0 and read else float("nan")
        row = {
            "time": time.strftime("%Y-%m-%d %H:%M:%S"), "target": target, "out": dec,
            "prompt_tokens": pt, "reused": reused, "read": read, "prompt_ms": pms,
            "prefill_tok_s": round(pp, 1), "ttft_s": round(num(rec.get("ttft_s"), ttft), 3),
            "decode_tok_s": round(num(rec.get("decode_tok_s")), 1),
            "client_tok_s": round((num(rec.get("output_tokens"), chunks) / wall) if wall > 0 else 0, 1),
            "hit_rate": round(num(rec.get("hit_rate")) * 100, 1),
            "pcie_share": rec.get("pcie_share"), "ssd_share": rec.get("ssd_share"),
            "finish": rec.get("finish"), "id": rec.get("id"), "wall_s": round(wall, 2),
            "output_tokens": int(num(rec.get("output_tokens"), chunks)),
            "draft_len": rec.get("draft_len"), "drafts_accepted": rec.get("drafts_accepted"),
            "drafts_offered": rec.get("drafts_offered"), "reasoning_tokens": rec.get("reasoning_tokens"),
            "group": group, "quant": eng.get("quant"), "kv_resident": eng.get("kv_resident"), "expert_slots": eng.get("expert_slots"),
            "arena_mib": eng.get("arena_mib"), "sys_free_mib": free0, "sys_total_mib": total0,
        }
        if row["output_tokens"] < 32:  # 출력이 짧으면 정상 상태 decode를 잰 게 아니다
            row["decode_tok_s"] = float("nan")
            print(f"      note: output_tokens={row['output_tokens']} -> decode_tok_s 비움(무의미)")
        rows.append(row)
        print(f"  [{i}] {group} in~{target}: prompt={pt} reused={reused} read={read} "
              f"pp={row['prefill_tok_s']} tok/s  ttft={row['ttft_s']}s  "
              f"decode={row['decode_tok_s']} tok/s  hit={row['hit_rate']}%  "
              f"draft_len={row['draft_len']}  ({row['id']})")

    if not rows:
        print("nothing measured")
        return 1

    print("\n--- summary (engine numbers) ---")
    for group in groups:
        sel = [r for r in rows if r["group"] == group]
        if not sel:
            continue
        med = lambda k: round(statistics.median(r[k] for r in sel if r[k] == r[k]), 1)
        print(f"  {group:>16} / {a.decode} out: prefill {med('prefill_tok_s'):>8} tok/s   "
              f"decode {med('decode_tok_s'):>6} tok/s   ttft {med('ttft_s'):>5} s   n={len(sel)}")

    if a.report:
        with open(a.report, "a", encoding="utf-8") as f:
            if not os.path.exists(a.report) or os.path.getsize(a.report) == 0:
                f.write("# Live bench\n")
            f.write(f"\n## {time.strftime('%Y-%m-%d %H:%M:%S')}"
                    + (f" — {a.label}" if a.label else "") + "\n\n")
            f.write("engine: " + ", ".join(f"`{k}={eng.get(k)}`" for k in ENGINE_KEYS if k in eng) + "\n\n")
            f.write("| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s |"
                    " decode tok/s | hit % | finish |\n")
            f.write("|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|\n")
            for r in rows:
                f.write(f"| {r['target']} | {r['out']} | {r['prompt_tokens']} | {r['reused']} | {r['read']} | "
                        f"{r['prompt_ms']} | {r['prefill_tok_s']} | {r['ttft_s']} | {r['decode_tok_s']} | "
                        f"{r['hit_rate']} | {r['finish']} |\n")
            f.write("\n")
            for group in groups:
                sel = [r for r in rows if r["group"] == group]
                if not sel:
                    continue
                med = lambda k: round(statistics.median(r[k] for r in sel if r[k] == r[k]), 1)
                f.write(f"- **{group} in / {a.decode} out**: prefill `{med('prefill_tok_s')}` tok/s, "
                        f"decode `{med('decode_tok_s')}` tok/s, ttft `{med('ttft_s')}` s, "
                        f"reused `{med('reused')}`, n={len(sel)}\n")
            f.write(f"\nraw rows: `{a.csv}`\n")
        print(f"report appended -> {a.report}")

    old = []
    if os.path.exists(a.csv):
        with open(a.csv, newline="", encoding="utf-8") as f:
            rd = csv.DictReader(f)
            head_csv, old = rd.fieldnames or [], list(rd)
        if head_csv != list(FIELDS):  # 스키마가 바뀌면 열이 어긋난다 -> 헤더 병합 후 재작성
            print(f"csv header changed -> rewriting {a.csv} ({len(old)} old rows kept)")
            with open(a.csv, "w", newline="", encoding="utf-8") as f:
                w = csv.DictWriter(f, fieldnames=list(FIELDS))
                w.writeheader()
                for r in old:
                    w.writerow({k: r.get(k) for k in FIELDS})
    with open(a.csv, "a", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(FIELDS), extrasaction="ignore")
        if not old:
            w.writeheader()
        w.writerows(rows)
    print(f"\nappended {len(rows)} rows ({fails} failed) -> {a.csv}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
