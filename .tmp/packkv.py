import json
import os
import sys

root, pack = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, 'tools'))
from model_file import ModelFile

mf = ModelFile(pack)
kv = json.loads(mf.read('meta').decode('utf-8'))['gguf_kv']
for k in sorted(kv):
    v = kv[k]
    if isinstance(v, list) and len(v) > 8:
        v = f'{v[:6]}... len {len(v)}'
    print(f'{k} = {v}')
