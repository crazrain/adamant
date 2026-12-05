#!/usr/bin/env python3
"""check_dialect.py - print which chat dialect the server picks for a pack, without starting anything.

Uses the server's own config path (serve.engine.modelfile.model_config) and serve.models.dialect_for,
so it answers exactly the question the server will answer at start.
Usage: python check_dialect.py <pack> <repo-root> <engine-bin>
"""
import sys


def main(pack, root, engine_bin):
    sys.path.insert(0, root)
    from serve.engine.modelfile import ModelSpec, model_config
    from serve.models import dialect_for

    spec = ModelSpec(pack, alias='check', gpu=[0], vision='dynamic', engine_words=())
    cfg = model_config(spec, engine_bin)
    arch = cfg.get('arch')
    proto = cfg.get('chat_protocol')
    d = dialect_for(arch, None, proto)
    print(f'arch={arch!r} chat_protocol={proto!r}')
    print(f'dialect={type(d).__name__} in_engine_vision={getattr(d, "in_engine_vision", None)}')
    t = d.template(None)
    print(f'template={type(t).__name__} source={getattr(t, "source", None)}')


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2], sys.argv[3])
