import os
import pathlib
import sys

root, pack = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, 'tools'))
from model_file import ModelFile
from gguf_reader import GGUFFile

mf = ModelFile(pack)
print('sections:', mf.names())
off, size = mf.section('gguf')
print(f'gguf section off={off} size={size/2**30:.1f} GiB')
fh = open(pack, 'rb')
fh.seek(off)
g = GGUFFile.__new__(GGUFFile)
g.path = pathlib.Path(pack)
g.metadata = {}
g.tensors = []
g.version = 0
g.alignment = 32
g._parse(fh)
print('tensors:', len(g.tensors))
print('by_type:', g.by_type())
l0 = [t for t in g.tensors if t.name.startswith('blk.0.')]
print(f'layer 0: {len(l0)} tensors')
for t in l0[:14]:
    print(f'  {t.name} {t.shape} {t.type_name}')
exp = [t for t in l0 if 'expr' in t.name or 'ffn' in t.name]
print(f'layer 0 expert-ish: {len(exp)}')
for t in exp[:10]:
    print(f'  {t.name} {t.shape} {t.type_name}')
