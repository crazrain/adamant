import json
import os
import sys

root, pack = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, 'tools'))
from model_file import ModelFile

mf = ModelFile(pack)
meta = json.loads(mf.read('meta').decode('utf-8'))
t = meta['tensors']
print('tensors:', len(t))
hits = [k for k in t if any(s in k.lower() for s in ('ple', 'ngram', 'n_gram', 'lookahead', 'per_layer', 'layer_input'))]
print('PLE-ish tensors:', len(hits))
for k in sorted(hits)[:12]:
    v = t[k]
    print(f'  {k}: type={v.get("type")} shape={v.get("shape")} bytes={v.get("bytes")}')
kv = meta['gguf_kv']
tot = sum(kv['qwen4exp.ple.head_vocab_sizes'])
print('pack head_vocab sum:', tot, 'head_vocab_sizes:', kv['qwen4exp.ple.head_vocab_sizes'])
print('pack head_offsets:', kv['qwen4exp.ple.head_offsets'])
print('pack layer_multipliers:', kv['qwen4exp.ple.layer_multipliers'])
print('pack ple.layers:', kv['qwen4exp.ple.layers'], 'heads_per_ngram', kv['qwen4exp.ple.heads_per_ngram'],
      'ngram_size', kv['qwen4exp.ple.ngram_size'], 'conv_kernel', kv['qwen4exp.ple.conv_kernel'])
