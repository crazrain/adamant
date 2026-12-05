#!/usr/bin/env python3
"""dump_prompt.py - render one prompt through the server's own dialect and print it verbatim.

Answers "what string does the model actually see" for a given message list and the kwargs the
service would pass. Usage: python dump_prompt.py <repo-root> [effort]
"""
import sys


def main(root, effort=None):
    sys.path.insert(0, root)
    from serve.models import dialect_for

    d = dialect_for('qwen4exp', None, 'qwen4')
    t = d.template(None)
    msgs = [{'role': 'user', 'content': '안녕'}]
    kw = {'add_generation_prompt': True}
    if effort:
        kw['reasoning_effort'] = d.effort_level(effort)
    out = t.render(msgs, tools=None, **kw)
    print(f'--- render(effort={effort!r}) {len(out)} chars')
    print(repr(out))
    print('--- verbatim')
    print(out)

    sysmsgs = [{'role': 'system', 'content': 'You are a coding assistant. Keep replies short.'},
               {'role': 'user', 'content': '안녕. 두 문장으로 답해줘.'}]
    out2 = t.render(sysmsgs, tools=None, **kw)
    print(f'--- render with system {len(out2)} chars')
    print(out2)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
