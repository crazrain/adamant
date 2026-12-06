# Qwen4 (qwen4exp) engine defects on the Ada/Ampere fork

Three defects in the `qwen4exp` path, each reproduced offline with `basalt --serve` and the bench
fixtures. No Python server, no chat template, no sampler involved. Measured on RTX 4090, 64 GiB RAM,
pack `models/Qwen4-35B-A3B-KO-Gate-Q8_0.basalt`.

Reproduce with `.tmp/q4fix-check.py` (starts `--serve` once, sends `GEN` over `data/bench/*.ids`,
decodes with the pack tokenizer, scores repetition). It refuses to start while an engine is already
up, so it cannot double-load next to serving.

## 1. Greedy output is not deterministic

Same engine, same session, same prompt, `temperature=0`, repeated three times:

| fixture | run 1 vs 2 | run 1 vs 3 |
|---|---|---|
| `conv.ids` (38 tokens) | diverges at token 3 | diverges at token 3 |
| `struct.ids` (98 tokens) | diverges at token 0 | diverges at token 0 |
| `prose.ids` (19 tokens) | diverges at token 1 | diverges at token 1 |

The replies are not near-misses; they are different texts (one run opens `To understand the
distinction…`, the next `# B-trees vs. LSM Trees: A Tale of Two Data Structures`).

Pinning placement does not help. With `--adapt-swaps 0 --peer-adapt-swaps 0` the same three fixtures
still diverge across runs, so expert placement is not the source.

This breaks the greedy-identity gate the project requires for any "bitwise-neutral" change: there is
no stable greedy output to compare against.

```
q4fix-check.bat --tokens 300 --repeat 3          # diverges
q4fix-check.bat --tokens 300 --repeat 3 --pin    # still diverges
```

The two fixes carried from upstream do not change it. Measured on an engine carrying the adaptive-copy
join (`1c15c2ce`) and the `route_prior` grid-dependency order (`be8ad0a2`), the same three fixtures
diverge at the same tokens (3 / 0 / 1), and the replies are again whole different texts. The 9 runs are
all coherent and on topic, so this is not degeneration: the decode is a stable distribution, not a fixed
point.

With the full cublasLt chain carried (`02dda5a0` base, `e83730fd` flag, `ed511041` #132, `789d6fac`
warn-once, and the `device_` member from `fa49a906`), the battery is clean — 9 runs of 300 tokens, no
repetition — and the divergence sits at token 0 (conv), 2 and 1 (struct), 0 (prose): the first token
already differs, so the verify window's width is not the source. On this machine the pinned algorithm
is rejected at some widths for the 2560 x 6144 shape (the engine names it, once) and `cublasGemmEx`
runs every width; `prefill_width_test` passes, so the fallback's bits are width-invariant here.

An atomic-accumulation explanation does not hold: the atomics in the `qwen4exp` kernels are counters and
flags (work-stealing queues, page-table claims, an error accumulator), not sums of the output.

The remaining variable between runs is the shape of the work, not its placement: with `--spec 7` the
verify window is as wide as the drafts accepted, so the same position is computed in a batch of a
different width from run to run, and a reduction over a different shape rounds differently. `--spec 0`
removes that variable and is the isolation arm.

```
q4race.bat --spec 0                              # no verify windows: fixed single-token shape
```

## 2. RAM grows per request until the machine stalls

Observed twice:

- 4 fixtures at `--max-context 32768`, the 4th being `prefill.ids` (16 647 tokens): RAM climbs until
  the machine stalls, during that prefill.
- 3 short fixtures at `--max-context 8192`, `--adapt-swaps 0`: RAM climbed and stalled by the third
  request. The engine itself stayed alive (`engine_alive=True`, `exit 0` on a clean run).

The engine's own watchdog (`start_memory_watchdog(1 GiB)`, `src/program/cli/startup.cpp`) only fires
below 1 GiB free, which is far too late to keep Windows responsive. Raising `--ram-reserve-mib` is
the mitigation, not the fix.

```
q4fix-check.bat --tokens 300 --repeat 3          # watch free RAM per request
```

## 3. `--kv fp16` fastfails on the first request

With `--kv fp16` the engine reaches `READY`, then dies during the first `GEN` with exit
`3221226505` = `0xC0000409` (`STATUS_STACK_BUFFER_OVERRUN`), leaving no error line in its log. The
same flags with `--kv int8` complete three 300-token requests cleanly.

The serving log shows the same family: `verify: layer 28 never rang (an illegal memory access was
encountered)`.

```
q4fix-check.bat --kv fp16      # fastfail
q4fix-check.bat --kv int8      # clean
```

## What is not the cause

Checked and clean, so stop looking there:

- **Chat protocol / dialect.** The pack declares `tokenizer.chat_protocol = qwen4` and
  `tokenizer.ggml.pre = qwen4`; `dialect_for` selects `Qwen4`. `serve/models/qwen4_encoding.py` is
  byte-identical to upstream (622 lines). `serve/models/qwen4.py` differs from upstream only in
  comments, the inert `call_in_reasoning = False`, and the video fields.
- **Prompt assembly.** Rendering an agent-shaped conversation (system rules + tool schema +
  assistant tool call + tool result + user turn) through `Qwen4ChatEncoder` produces a well-formed
  prompt: turn markers balanced, tool markup balanced, tool result opens on its own turn.
- **The sampler.** The serving sampler (`temperature=1.0 top_p=0.95 top_k=20`) over the bench
  fixtures produces coherent text, no repetition.
- **Short-prompt decode quality.** Greedy over `conv`/`struct`/`prose` gives correct, coherent text
  (B-tree vs LSM explanation, valid JSON, an Odyssey essay). The model is not globally broken.
- **The MoE tail warning.** `the device-planned MoE tail is off: an expert format the kernels do not
  cover` only zeroes `route_tail_skip_` and `route_prior_` (`src/models/qwen4exp/decode/verify/
  expert_resources.cpp`), which are prefetch/placement heuristics, not the math.
- **The pack.** Confirmed good by its users; the defects reproduce with the engine's own bench
  fixtures, which are plain English token id lists.

## Consequences for serving

Serving inherits all three: unstable greedy output means the same request answers differently between
sessions, per-request RAM growth means long agent sessions stall the machine, and the fp16 KV
fastfail is why the identity harness could not run until `--kv int8` was passed.

Order of work: the RAM leak first (it stalls the machine), then determinism (nothing can be
compared until it is stable), then the fp16 KV fault.

## Carried from upstream

Adamant's `qwen4exp` is ~40 upstream commits behind (all 2026-12-01..12-05). Carried:

- `qwen4exp: the adaptive copies' worker joined before the round is read again` (upstream `1c15c2ce`).
  A batch round handed the adaptive tier's RAM copies to a `JobRunner` worker and went on; `xq_advance`
  read and cleared `xq` / `xq_copy_ok` while the worker still indexed them, so the worker's writes
  landed in freed or reused heap. This is the strongest candidate for defects 1 and 2: it is a race,
  and it runs on every request that swaps experts (`adaptive swaps: N into the VRAM tier`).
- `qwen4exp: route_prior's logits are read after its grid dependency wait` (upstream `be8ad0a2`). The
  logits pointer was `const __restrict__`, so nvcc could hoist its 16 loads above `griddepcontrol.wait`.
- The cublasLt chain, in order: `02dda5a0` (the base: the `lt_` / `ws_bytes_` / `device_` members, the
  includes, the main card's heuristic per product shape), `e83730fd` (`--diag-main-card-bits`; its
  `qfn_run.cpp` SM-count hunk is not carried — the split/peer planning code diverged), `ed511041`
  (#132: one pinned algorithm per dense prompt product shape), `789d6fac` (warn once when a runtime
  width rejects the pinned algorithm). `device_` and its init assignments come from `fa49a906`, whose
  multi-GPU guards are not carried.

Not carried, and why:

- `ecbc548c qwen4exp, core: fix 2D strided KV state copy for elastic grouped QsaKvGroup in prompt-split`
  — picked once, reverted (`4b2d8dcd`): it reads `QsaState::page_mul` and `QsaState::kv_group`, and the
  elastic grouped `QsaKvGroup` layout does not exist on this target. The files it touches are all
  present, which is why the pick looked clean; the fields are not. It needs `QsaKvGroup` first.
- `9c51e137 verify: give a GDN row the same bits in solo and batch windows` — the fix's subject
  (`mid_chain.cu`) does not exist here. The shared layout decision it adds (`dense_tc_layout`) is the
  relevant part: `src/models/qwen4exp/kernels/dense_tc.cu:1071` picks a layout from `sm_count()`, and
  a 128-SM part takes the branch a 160-SM part never does.
- `791ba5fe`, `b2381867`, `60af88c0` (slot releases: image position range, M-RoPE range, the prompt's
  loan) — these are the RAM-growth candidates, all in `serve/qfn_slots.cpp`, which this fork does not
  have; they need a hand port.
- `3536659f` (fp4_fused scratch bloat, chunk_plan tail) — partly applicable; `prefill/chunk_plan.hpp`
  and `prefill/expert_fp4.cpp` are absent here.

The Windows box runs an older HEAD than the macOS clone and carries its own local edits, so a fix has
to be checked for the **symbols** it needs on both, not just for the files it touches. Those edits are
now committed there as 14 logical commits (2026-12-06), so the porting state is auditable on both.

## Related fixes already made

- `serve/chat_template.jinja` — a conversation opening on a tool result emitted the tool-response
  block with no opening turn; restored upstream's turn header, pinned by
  `serve/tests/test_chat_tool_results.py`. This is the Jinja path (Qwen / Flash-Next), not Qwen4.
- `tools/greedy_identity.py` (upstream's 296-line version), `tools/batch_identity.py`,
  `tests/program/batch_spec_identity_test.py` — carried from upstream; they default to fp16 KV, so
  pass `-- --kv int8` on this pack.
