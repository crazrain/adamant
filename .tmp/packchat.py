#!/usr/bin/env python3
"""packchat.py - print the pack's meta section keys, and the values that decide the chat protocol.

Usage: python packchat.py <pack> [repo-root] [key-substring ...]
"""
import json
import os
import sys


def main(path, root, subs):
    sys.path.insert(0, os.path.join(root, 'tools'))
    from model_file import ModelFile

    mf = ModelFile(path)
    meta = json.loads(mf.read('meta').decode('utf-8', 'replace'))
    print('meta keys:', ', '.join(sorted(meta)))
    for k in sorted(meta):
        if subs and not any(s in k.lower() for s in subs):
            continue
        s = repr(meta[k])
        if len(s) > 300:
            s = s[:300] + f' ... ({len(s)} chars)'
        print(f'{k} = {s}')
    kv = meta.get('gguf_kv') or {}
    print(f'gguf_kv keys ({len(kv)}):')
    for k in sorted(kv):
        if subs and not any(s in k.lower() for s in subs):
            continue
        s = repr(kv[k])
        if len(s) > 300:
            s = s[:300] + f' ... ({len(s)} chars)'
        print(f'  {k} = {s}')


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2], sys.argv[3:])
