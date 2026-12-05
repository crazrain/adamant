import json
import os
import sys

root, pack = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, 'tools'))
from model_file import ModelFile

mf = ModelFile(pack)
lay = mf.read('experts.layout').decode('utf-8', 'replace')
lines = [l for l in lay.splitlines() if l.strip()]
print('layout lines:', len(lines))
for l in lines[:3]:
    print('  ', l[:150])
print('  ...')
print('  ', lines[-1][:150])
meta = mf.read('meta').decode('utf-8', 'replace')
try:
    d = json.loads(meta)
    keys = [k for k in d if any(s in k.lower() for s in ('expert', 'topk', 'top_k', 'n_ff', 'n_embd', 'head', 'hc', 'layer', 'swiglu', 'mtp', 'vocab'))]
    print('meta keys of interest:', len(keys))
    for k in sorted(keys)[:28]:
        print(f'  {k} = {d[k]}')
except Exception as e:
    print('meta is not json:', e, meta[:200])
