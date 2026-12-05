import json, struct, sys
p = sys.argv[1]
f = open(p, 'rb')
ver, nsec, fb = struct.unpack('<IIQ', f.read(24)[8:24])
f.read(40)
secs = {}
for i in range(nsec):
    e = f.read(128)
    secs[e[:64].split(b'\0')[0].decode()] = struct.unpack('<QQ', e[64:80])
f.seek(secs['meta'][0])
m = json.loads(f.read(secs['meta'][1]))
for k in ('mtp', 'vision', 'checkpoint', 'conversions', 'converter', 'license'):
    v = m.get(k)
    print('=== meta.%s ===' % k)
    print(json.dumps(v, ensure_ascii=False, indent=1)[:1400])
types = {}
for n, t in (m.get('tensors') or {}).items():
    types[t['type']] = types.get(t['type'], 0) + t['bytes']
print('=== 텐서 타입별 바이트 ===')
for k, v in sorted(types.items(), key=lambda x: -x[1]):
    print('  %-10s %15d' % (k, v))
