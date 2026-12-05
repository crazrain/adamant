import json, struct, sys

p = sys.argv[1]
f = open(p, 'rb')
hdr = f.read(64)
magic, ver, nsec, file_bytes = struct.unpack('<8sIIQ', hdr[:24])
print('magic', magic, 'version', ver, 'n_sections', nsec, 'file_bytes', file_bytes, 'st_size', __import__('os').path.getsize(p))

secs = {}
for i in range(nsec):
    e = f.read(128)
    if len(e) < 128:
        break
    name = e[:64].split(b'\0')[0].decode('utf-8', 'replace')
    off, by = struct.unpack('<QQ', e[64:80])
    secs[name] = (off, by)

off, by = secs['meta']
f.seek(off)
m = json.loads(f.read(by))
print('=== meta 키 ===', sorted(m.keys()))
for k in sorted(m):
    v = m[k]
    if isinstance(v, (str, int, float, bool)) and k != 'gguf_kv':
        print('  meta.%s = %s' % (k, v))
    elif isinstance(v, dict) and k not in ('gguf_kv', 'tensors', 'provenance'):
        print('  meta.%s: dict(%d) %s' % (k, len(v), sorted(v)[:12]))
    elif isinstance(v, list):
        print('  meta.%s: list(%d)' % (k, len(v)))

gk = m.get('gguf_kv') or {}
print('=== gguf_kv (%d 키) ===' % len(gk))
for k in sorted(gk):
    v = gk[k]
    if isinstance(v, list):
        print('  %s = [%d] %s' % (k, len(v), ascii((v[:5] + ['...']) if len(v) > 5 else v)))
    else:
        print('  %s = %s' % (k, v))

t = m.get('tensors') or {}
print('=== tensors:', len(t))
for n in list(t)[:3]:
    print('  ', n, t[n])
for key in ('experts.layout', 'dense.index'):
    if key in secs:
        o, b = secs[key]
        f.seek(o)
        print('=== %s (%d B) ===' % (key, b))
        print(f.read(b).decode('utf-8', 'replace')[:1200])
