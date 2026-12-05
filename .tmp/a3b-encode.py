"""Encode a prompt string with a pack's tokenizer directory; write the ids one file."""
import json
import sys
from pathlib import Path

root, tdir, text, out = sys.argv[1], Path(sys.argv[2]), sys.argv[3], Path(sys.argv[4])
sys.path.insert(0, str(Path(root).resolve() / "tools"))
import tokenizer as ST  # noqa: E402

vocab = json.loads((tdir / "vocab.json").read_text(encoding="utf-8"))
tokens = [None] * len(vocab)
for t, i in vocab.items():
    tokens[i] = t
merges = (tdir / "merges.txt").read_text(encoding="utf-8").split("\n")
types = json.loads((tdir / "token_type.json").read_text(encoding="utf-8"))
pre = json.loads((tdir / "tokenizer.json").read_text(encoding="utf-8")).get("pre", "qwen35")
tk = ST.Tokenizer(tokens, merges, types, pre=pre)
ids = tk.encode(text)
out.write_text(" ".join(str(i) for i in ids), encoding="utf-8")
print(f"n={len(ids)} wrote {out}")
print("roundtrip:", ascii(tk.decode(ids)))
