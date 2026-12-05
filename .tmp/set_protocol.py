#!/usr/bin/env python3
"""set_protocol.py - declare a pack's chat protocol in its gguf_kv, reversibly.

A pack with no `tokenizer.chat_protocol` key makes the server fall back to the compatibility
dialect; the Qwen4 encoder only runs when the pack declares `qwen4`. This writes the key into the
pack's meta section through the repo's own `append_section`, which keeps an undo directory, so
`--undo` restores the file bit for bit.

Usage:
  python set_protocol.py <pack> <repo-root> --set qwen4 [--undo-dir DIR]
  python set_protocol.py <pack> <repo-root> --undo DIR
"""
import argparse
import json
import os
import sys
import tempfile
import time


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('pack')
    ap.add_argument('root')
    ap.add_argument('--set', dest='protocol')
    ap.add_argument('--undo-dir')
    ap.add_argument('--undo')
    a = ap.parse_args()

    sys.path.insert(0, os.path.join(a.root, 'tools'))
    from model_file import ModelFile, append_section, undo_append

    if a.undo:
        undo_append(a.pack, a.undo)
        print(f'undone from {a.undo}')
        return

    if not a.protocol:
        sys.exit('need --set PROTOCOL (or --undo DIR)')

    mf = ModelFile(a.pack)
    if not mf.verify('meta'):
        sys.exit('meta section hash mismatch: refusing')
    meta = json.loads(mf.read('meta').decode('utf-8'))
    kv = meta.get('gguf_kv')
    if not isinstance(kv, dict):
        sys.exit('meta has no gguf_kv dict')
    key = 'tokenizer.chat_protocol'
    old = kv.get(key)
    if old == a.protocol:
        print(f'already {key}={old}; nothing to do')
        return
    kv[key] = a.protocol
    new_meta = json.dumps(meta, ensure_ascii=False, separators=(',', ':')).encode('utf-8')

    undo = a.undo_dir or (a.pack + '.undo-' + time.strftime('%Y%m%d-%H%M%S'))
    # append_section creates the undo dir itself, so the section source lives outside it
    fd, src = tempfile.mkstemp(prefix='chat_protocol-', suffix='.bin')
    with os.fdopen(fd, 'wb') as f:
        f.write(a.protocol.encode('utf-8'))

    free = os.statvfs(os.path.dirname(os.path.abspath(a.pack))).f_bavail * 4096 if hasattr(os, 'statvfs') else None
    need = 2 * (len(new_meta) + (1 << 20))
    if free is not None and free < need:
        sys.exit(f'{free // 2**20} MiB free, needs {need // 2**20} MiB')

    append_section(a.pack, 'chat_protocol', src, new_meta, undo)
    print(f'set {key}={a.protocol} (was {old!r}); undo dir {undo}')

    back = ModelFile(a.pack)
    print('verify meta:', back.verify('meta'))
    print('read back:', json.loads(back.read('meta').decode('utf-8'))['gguf_kv'].get(key))


if __name__ == '__main__':
    main()
