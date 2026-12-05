import os
import pathlib
import sys

root, pack = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, 'tools'))
from model_file import ModelFile
from gguf_reader import GGUFFile

mf = ModelFile(pack)
off, size = mf.section('gguf')
with open(pack, 'rb') as fh:
    fh.seek(off)
    head = fh.read(8 << 20)
at = head.find(b'GGUF')
print(f'gguf magic at section+{at}')
if at < 0:
    raise SystemExit(0)
import io
g = GGUFFile.__new__(GGUFFile)
g.path = pathlib.Path(pack)
g.metadata = {}
g.tensors = []
g.version = 0
g.alignment = 32
g._parse(io.BytesIO(head[at:]))
keys = [k for k in g.metadata if any(s in k for s in ('layer', 'expert', 'head', 'length', 'feed_forward', 'embedding', 'vocab', 'attention', 'swiglu', 'mtp', 'hc', 'norm', 'rope', 'alpha', 'dim'))]
print('tensors:', len(g.tensors), 'meta keys:', len(g.metadata))
for k in sorted(keys):
    v = g.metadata[k]
    if isinstance(v, list) and len(v) > 8:
        v = f'{v[:6]}... len {len(v)}'
    print(f'  {k} = {v}')
