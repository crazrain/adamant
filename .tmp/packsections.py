#!/usr/bin/env python3
"""packsections.py - list a .basalt pack's sections and print the chat-relevant metadata.

Uses the repo's own reader (tools/model_file.py), so it reads exactly what the server reads.
Usage: python packsections.py <pack> [repo-root]
"""
import json
import os
import sys


def main(path, root):
    sys.path.insert(0, os.path.join(root, 'tools'))
    from model_file import ModelFile

    mf = ModelFile(path)
    names = list(mf.names())
    print('sections:')
    for n in names:
        try:
            off, size = mf.section(n)
            print(f'  {n}: {size} B')
        except Exception as e:                                    # noqa: BLE001
            print(f'  {n}: ? {e}')

    for n in names:
        low = n.lower()
        if low.endswith('.json') or low in ('meta', 'metadata'):
            raw = mf.read(n)
            try:
                data = json.loads(raw.decode('utf-8', 'replace'))
            except Exception:                                      # noqa: BLE001
                print(f'{n}: not json ({len(raw)} B)')
                continue
            print(f'--- {n} keys:')
            if isinstance(data, dict):
                for k in sorted(data):
                    v = data[k]
                    s = repr(v)
                    if len(s) > 220:
                        s = s[:220] + f' ... ({len(s)} chars)'
                    print(f'  {k} = {s}')
            else:
                print(f'  (a {type(data).__name__} of {len(data)})')
        if low.endswith('.jinja') or 'template' in low:
            raw = mf.read(n)
            t = raw.decode('utf-8', 'replace')
            print(f'--- {n}: {len(t)} chars, head: ' + ' '.join(t[:200].split()))
        if low.endswith('.gguf') or 'gguf' in low:
            off, size = mf.section(n)
            raw = mf.read(n)[:4096]
            print(f'--- {n}: {size} B, GGUF magic at {raw.find(b"GGUF")}')


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else r'D:\study\ai\adamant')
