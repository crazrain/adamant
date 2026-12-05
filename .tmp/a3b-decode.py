"""Decode a token id list with a pack's tokenizer directory; write utf-8, print an ascii-safe preview."""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(sys.argv[1]).resolve() / "tools"))
import tokenizer as ST  # noqa: E402

tdir, ids_file = Path(sys.argv[2]), Path(sys.argv[3])
vocab = json.loads((tdir / "vocab.json").read_text(encoding="utf-8"))
tokens = [None] * len(vocab)
for t, i in vocab.items():
    tokens[i] = t
merges = (tdir / "merges.txt").read_text(encoding="utf-8").split("\n")
types = json.loads((tdir / "token_type.json").read_text(encoding="utf-8"))
pre = json.loads((tdir / "tokenizer.json").read_text(encoding="utf-8")).get("pre", "qwen35")
tk = ST.Tokenizer(tokens, merges, types, pre=pre)
raw = ids_file.read_text(encoding="utf-8").strip()
ids = [int(x) for x in raw.replace(",", " ").split()]
text = tk.decode(ids)
ids_file.with_suffix(".txt").write_text(text, encoding="utf-8")
print(f"n={len(ids)}  wrote {ids_file.with_suffix('.txt')}")
print(ascii(text[:300]))
