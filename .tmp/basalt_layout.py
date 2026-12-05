import sys

path = sys.argv[1]
needle = b'# experts v'
with open(path, 'rb') as f:
    at = -1
    pos = 0
    chunk = 1 << 22
    tail = b''
    while True:
        buf = f.read(chunk)
        if not buf:
            break
        data = tail + buf
        i = data.find(needle)
        if i >= 0:
            at = pos - len(tail) + i
            blob = data[i:i + 4096]
            break
        pos += len(buf)
        tail = buf[-16:]
if at < 0:
    raise SystemExit('layout header not found')
end = blob.find(b'\0')
text = blob[:end if end >= 0 else len(blob)].decode('utf-8', 'replace')
lines = text.splitlines()
print('offset', at, 'lines', len(lines))
for ln in lines[:6]:
    print(repr(ln))
print('...')
for ln in lines[-3:]:
    print(repr(ln))
