import json
import os
import sys

root, pack = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, 'tools'))
from model_file import ModelFile

mf = ModelFile(pack)
for name in mf.names():
    off, size = mf.section(name)
    print(f'{name}: {size} B')
meta = json.loads(mf.read('meta').decode('utf-8'))
print('meta top keys:', sorted(meta.keys()))
for k in sorted(meta.keys()):
    v = meta[k]
    s = json.dumps(v, ensure_ascii=False)
    print(f'  {k}: {s[:220]}')
