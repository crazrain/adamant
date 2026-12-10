BRIDGE-REQ:a3bk10-1

# Qwen4-35B-A3B 서빙: verify 게이트의 `ss.k != 10` 판정 요청

Adamant(Basalt 포크, RTX 4090 24GB Windows 단일 GPU, Qwen3.8-Flash-Next 운영)에서
upstream의 Qwen4 어댑터를 이용해 **Qwen4-35B-A3B** 팩을 서빙하려 합니다.
지금 막힌 지점이 커널 계약 판정이라 코드 임의 수정 전에 확인합니다.

## 1. 팩 실측 (pack meta JSON에서 직접 읽은 값)

```
qwen4exp.block_count            = 40
qwen4exp.expert_count           = 256
qwen4exp.expert_used_count      = 8          <-- ss.k = 8
qwen4exp.embedding_length       = 2048
qwen4exp.attention.head_count   = 16 / head_count_kv = 2 / key_length = 256
qwen4exp.attention.indexer.key_length = 128 / head_count = 4 / top_k = 2048
qwen4exp.attention.compress_ratios = [0,0,0,4, ...]   (idx_block = 4)
qwen4exp.full_attention_interval = 4
qwen4exp.ssm.state_size         = 128
qwen4exp.ssm.conv_kernel        = 4
qwen4exp.ssm.group_count        = 16 / time_step_rank = 32
qwen4exp.hyper_connection.count = 4 / low_rank = 256
qwen4exp.expert_feed_forward_length = 512 (shared 512)
qwen4exp.ple.layers = [1] / embedding_length_per_layer_input = 128
sections: dense, dense.index, experts, experts.layout, gguf, mtp/dense, mtp/dense.index,
          mtp/experts, vision/mmproj, vision/text_vocab, hc8, meta, tokenizer/*
mtp: expert_format q2_0
```

`include/basalt/models/qwen4exp/shape.hpp`의 빌드된 shape:
```cpp
inline constexpr Shape kFlash{2560, 24, 48, 128, 640, 320};
inline constexpr Shape kMoe {2048, 16, 32, 256, 512, 320};
inline constexpr Shape kA3b {2048, 16, 32, 128, 512, 256};   // 이 팩과 일치
```
`fused_gr.cu`는 `q4_a3b` 인스턴스를 갖고 `fused_gr_supported(n_embd,hc,hc_lr)`은
`n_embd==N && hc==HC && hc_lr==LR` (`fused_gr_body.inc:687`)입니다.

## 2. 지금 오류와 게이트

부트스트랩 프로파일(40x256, 10240쌍)을 `data/profiles/qwen4exp-40x256.prof`에 넣고
config의 `expert-profile`/`expert-profile-save`를 그 파일로 묶자 첫 게이트는 통과했습니다:
`loaded 34.5GiB 15.1s cuda0=21.0GiB ram=13.5GiB`, `kv 0.5/3.3GiB elastic`.

그 다음에 나는 오류:
```
[server] error: verify: geometry differs from the artifact's
```

출처 `src/models/qwen4exp/decode/verify/lifecycle.cpp:141`:
```cpp
if (!basalt::kernels::fused_gr_supported(g.n_embd, g.hc, g.hc_lr) || ss.k != 10 ||
    g.ssm_state_size != 128 || g.ssm_d_conv != 4) {
    err = "verify: geometry differs from the artifact's";
    return false;
}
```
ssm 128 / d_conv 4는 팩과 일치하고 fused_gr도 통과하므로 실패 항은 **`ss.k != 10`** 하나입니다
(팩은 top-k 8).

## 3. k=10이 진짜 계약인지 감사한 결과 (실제 소스)

k가 런타임 파라미터인 곳:
- `decode/verify/expert_execution.cpp:40,63` — `pa.k = (int) ss_->k;`
- `decode/verify/execution.cpp:261,264`, `batch_execution.cpp:205,207,370` — `pool(..., ss_->k, ...)`
- `decode/verify/expert_resources.cpp:38` — `max_t_ * ss_->k > kDmCap` ("the window is too large")
- `decode/verify/expert_resources.cpp:53` — `const int64_t ... K = ss_->k;` (버퍼 사이징에 K 사용)
- `decode/verify/expert_resources.cpp:191` — `w->k = (int) K;`
- `decode/verify/lifecycle.cpp:161` — `const uint64_t ... K = (uint64_t) ss.k;`
- `include/basalt/models/qwen4exp/kernels/dec_moe.hpp:23` — `constexpr int kDmCap = 128; ///< entries per window: kVerifyMaxT tokens x top-10 fit`
- ptab는 `LE*8` (layer×expert 테이블)로 k와 무관 (`expert_resources.cpp:85,128,170`)

prefill은 같은 검사를 **런타임 값**으로 합니다 (`prefill/lifecycle.cpp:64`):
```cpp
if (g.n_embd != N || g.hc != HC || g.hc_lr != LR || g.n_expert < 1 || ss.k != K) {
    err = "prefill: geometry differs from the artifact's"; return false;
}
```
그리고 `prefill/common.hpp:29`는 `g_dims.K = g.n_expert_used;` — K가 geometry에서 옵니다.

로더는 top-k를 1..10 허용합니다 (`src/models/qwen4exp/meta.hpp:139`):
```cpp
if (!out.dense() && (out.n_expert_used < 1 || out.n_expert_used > 10 || out.n_expert_used > out.n_expert))
    refused += "... qwen4exp.expert_used_count = ..., the engine picks 1 to 10 of the layer's ... experts";
```

네이티브 디코드 경로는 k=8을 별도 분기로 처리합니다 (`decode/layer.cpp:289,308`):
```cpp
if (g.n_expert == 512 && k == 10) { ... }              // Flash-Next 전용 패스트 경로
const bool batched = !(g.n_expert == 512 && k == 10);  // 그 외는 batched 경로
```
`kernels/native_moe.cu:273`도 `... && k <= 10` (런타임 상한).

kernel 헤더에 `= 10` 상수는 없습니다(`include/basalt/models/qwen4exp/kernels/*.hpp` grep 0건).
전체 저장소에서 k에 대한 리터럴 10 게이트는 **verify/lifecycle.cpp:141 한 곳**입니다.

## 4. 서빙에서 verifier를 우회할 수 없다는 사실

- `serve/verify.cpp:136` — `ver.init(..., std::max({o.spec, o.batch, 2}), err)`는 **무조건** 실행됩니다.
  verifier는 speculative 전용이 아니라 서빙 디코드 자체(윈도우)입니다.
- `load/decode.cpp:59` — `if (spec_pos >= 0 && ...)`로 진입하고 `spec_pos`는 토큰 위치라 항상 ≥0.
  그래서 `spec 0`으로도 verifier 생성을 피할 수 없습니다(실측: spec=0에서도 같은 오류).

## 5. 질문

1. `ss.k != 10`은 **디바이스 코드가 10으로 컴파일된 진짜 계약**입니까, 아니면 상한(10)을
   리터럴로 쓴 **보수적 assert**입니까? k=8에서 실제로 깨지는 지점이 있다면 파일/커널로 지적해 주세요.
2. assert가 맞다면 완화를 어떻게 하는 것이 upstream 계약에 맞습니까?
   `ss.k > 10` 거부(로더의 1..10과 정합)가 맞습니까, 아니면 shape별 상한을 두는 형태입니까?
3. 완화 시 함께 확인해야 할 곳이 있습니까? 제가 찾은 후보: MTP 헤드(`mtp.bind`, `set_max_drafts`),
   peer 티어 엔트리, hit scratch, QSA selection width(`qsa_selection_width(kTopkMaxCells, s)`),
   batch 슬롯(`init_slots`), `kDmCap` 사이징(`max_t * k <= 128`와 `kVerifyMaxT`의 관계).
4. 게이트를 건드리지 않고 k=8 Qwen4 팩을 이 엔진에서 서빙하는 **지원되는 경로**가 있습니까?
   (플래그, config 키, 빌드 옵션, 또는 의도된 미지원?)
5. 이런 변경에 필요한 최소 검증 세트는? (포크 규칙: 그리디 동일성, 커널 parity test, microbench,
   PPL/KLD의 decode 경로 `basalt-bench --quality`) k=8 경로에 대해 특히 무엇을 봐야 합니까?
6. 성능 관점: verify 윈도우의 처리량이 k에 어떻게 의존합니까? k=8 윈도우는 k=10 대비
   어떤 방향의 변화가 예상됩니까(추정임을 명시)?

## 6. 제약

- upstream 코드를 재작성하지 않고 **최소한으로** 통합합니다. 범위를 넘는 리팩터링은 하지 않습니다.
- 실측하지 않은 성능 수치는 확정적으로 쓰지 않습니다.
- 답을 받은 뒤 제가 구현하고, 결과를 다시 라운드로 되돌려 검수받겠습니다.

BRIDGE-REQ-END:a3bk10-1
