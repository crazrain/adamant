import json, urllib.request, time
base = "http://127.0.0.1:8080"
body = open(r"C:\Users\crazrain\runaway-req.json", "rb").read()
req = urllib.request.Request(base + "/v1/chat/completions", data=body,
                             headers={"Content-Type": "application/json"})
t0 = time.time()
d = json.load(urllib.request.urlopen(req, timeout=240))
c = d["choices"][0]
print("finish:", c.get("finish_reason"),
      "| completion_tokens:", d.get("usage", {}).get("completion_tokens"),
      "| content_len:", len(c["message"].get("content") or ""),
      "| secs:", round(time.time() - t0, 1))
logs = urllib.request.urlopen(base + "/api/logs", timeout=10).read().decode("utf-8", "replace")
hits = [l for l in logs.splitlines() if "degenerate" in l.lower()]
print("guard_log_lines:", len(hits))
for l in hits[-3:]:
    print("LOG:", l[:220])
