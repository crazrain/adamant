import json
import os
import sys

root, pack = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, 'tools'))
from model_file import ModelFile


def safe(w):
    return w.replace('|', '!').replace('<', 'LT').replace('>', 'GT')


mf = ModelFile(pack)
vocab = json.loads(mf.read('tokenizer/vocab.json').decode('utf-8'))
types = json.loads(mf.read('tokenizer/token_type.json'))
tok = json.loads(mf.read('tokenizer/tokenizer.json').decode('utf-8'))
print('special_ids:', {safe(k): v for k, v in (tok.get('special_ids') or {}).items()})
print('vocab_size:', tok.get('vocab_size'), 'len types:', len(types), 'type values:', sorted(set(types)))

WANT = ['<think>', '</think>', '<|im_start|>', '<|im_end|>', '<|endoftext|>',
        '<|vision_start|>', '<|vision_end|>', '<|image_pad|>', '<|video_pad|>',
        '<tool_call>', '<tool_result>', '<tool_response>', '<|object_ref_start|>']
for w in WANT:
    i = vocab.get(w)
    print(f'{safe(w)}: id={i} type={types[i] if i is not None and i < len(types) else None}')

ctrl = sorted([(i, t) for t, i in vocab.items() if types[i] == 3])
print(f'control tokens (type 3), {len(ctrl)}:')
print(', '.join(f'{safe(t)}={i}' for i, t in ctrl))
