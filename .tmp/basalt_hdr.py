import json, struct, sys

p = sys.argv[1]
f = open(p, 'rb')
hdr = f.read(64)
magic, ver, nsec, file_bytes = struct.unpack('<8sIIQ', hdr[:24])
print('magic', magic, 'version', ver, 'n_sections', nsec, 'file_bytes', file_bytes)

secs = {}
for i in range(nsec):
    e = f.read(128)
    if len(e) < 128:
        break
    name = e[:64].split(b'\0')[0].decode('utf-8', 'replace')
    off, by = struct.unpack('<QQ', e[64:80])
    secs[name] = (off, by)
    print('  %-22s off=%14d bytes=%13d' % (name, off, by))

NEED = ('general.architecture', 'general.name', 'general.file_type', 'general.quantization_version',
        'qwen4exp.context_length', 'qwen4exp.vocab_size', 'qwen4exp.quantize', 'qwen4exp.enable_ple',
        'tokenizer.chat_protocol', 'tokenizer.ggml.model', 'tokenizer.ggml.pre', 'general.sampling.temp')
for n in ('tokenizer/tokenizer.json',):
    if n in secs:
        off, by = secs[n]
        f.seek(off)
        print('=== %s (%d B) ===' % (n, by))
        print(f.read(min(by, 4096)).decode('utf-8', 'replace'))
if 'meta' in secs:
    off, by = secs['meta']
    f.seek(off)
    raw = f.read(min(by, 1 << 22))
    try:
        m = json.loads(raw)
    except Exception as ex:
        print('meta JSON 파싱 실패', ex, '버이트', len(raw))
        m = {}
    print('=== meta 키 ===', sorted(m.keys()))
    for k in ('name', 'format', 'version', 'type', 'quantize', 'quantization'):
        if k in m:
            print('  meta.%s =' % k, m[k])
    gk = m.get('gguf_kv', {})
    print('=== gguf_kv (%d 키) ===' % len(gk))
    for k in sorted(gk):
        if k.startswith(NEED):
            v = gk[k]
            print('  ', k, '=', (v[:6] + ['...']) if isinstance(v, list) and len(v) > 6 else v)
    for k in sorted(gk):
        if any(s in k for s in ('video', 'vision', 'ple', 'mtp', 'drafter', 'experts', 'quant')):
            v = gk[k]
            if not isinstance(v, list):
                print('  *', k, '=', v)
    for k in ('tensors',):
        if k in m:
            t = m[k]
            print('=== tensors:', len(t), '개, 예시 3 ===')
            for n in list(t)[:3]:
                print('  ', n, t[n])
