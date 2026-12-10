# Qwen4-35B-A3B 가 adamant(Flash-Next 엔진)에서 출력만 `!!!` 로 수렴 — 원인 좁히기 검토 요청

BRIDGE-REQ:a3b-degen-rootcause

## 0. 요청
아래는 실측 사실만 적었다. `!!!` 반복(퇴행 출력)을 내는 원인의 우선순위와,
**재빌드 없이** 국소화를 좁히는 가장 값싼 실험 순서를 잡아다오. 필요하면 네가 코드를 직접 써도 된다.
추측은 "추측"임을 표시해서 답해다오.

## 1. 상황
- adamant = Basalt/Strata 포크, CUDA sm_89(4090 1장 + iGPU 혼합 아님, 96 GB RAM, Windows).
- 원래는 Qwen3.8-Flash-Next 전용. `include/basalt/cuda_target.hpp` 와 `src/models/qwen4exp/meta.hpp` 의
  "built shapes" 게이트가 폭을 결정한다.
- 내가 포팅한 브랜치 `adamant-a3b2` 에서 Qwen4-35B-A3B-KO-Gate-Q8_0.basalt 를 로딩/디코드까지 갔다.
  빌드 산출물: `basalt.a3b.exe`. 서빙은 사용자가 직접 재시작한다(나는 서빙을 내릴 수 없다).

## 2. 팩의 실측 지오메트리 (GGUF 메타데이터에서 읽은 값)
```
n_embd 2048, block_count 40
attention.head_count 16, head_count_kv 2
attention.key_length 256, value_length 256        # head_dim 256
rope.dimension_count 64, dimension_sections [11,11,10,0], mrope_interleaved true, freq_base 1e7
full_attention_interval 4
attention.recurrent_layers [40] = True,True,True,False,True,...   # layer%4==3 이 full attention
attention.compress_ratios [40] = 0,0,0,4,0,...                     # 첫 nonzero = 4
attention.indexer.head_count 4, indexer.key_length 128, indexer.top_k 2048
expert_count 256, expert_used_count 8, expert_feed_forward_length 512,
expert_shared_feed_forward_length 512, expert_weights_norm true
ple.layers [1], ple.ngram_size 3, ple.heads_per_ngram 8, ple.conv_kernel 4,
ple 16 heads (head_offsets / head_vocab_sizes 약 1e7 each),
ple table tensor shape [128, 160003584] type Q8_0, ple.layer_multipliers 3개의 큰 정수
ssm_conv1d.weight shape [4, 8192]
experts.layout: 모든 layer gu_type 8 d_type 8, blob_bytes 3,342,336
  = 256 experts x (gate 2048x512 + up 2048x512 + down 512x2048) Q8_0
```
- 엔진의 built-shape 튜플은 `(embd, heads, gdn_v, idx_key_dim, ff, lr)` 이고
  Flash-Next 는 `(2560, 24, 48, 128, 640, 320)`, 이 팩은 `(2048, 16, 32, 128, 512, 256)`.
  `head_dim(key_length)` 은 튜플에 없고 메타에서 읽는다(layout.hpp 기본값 256, Flash 도 256).
- `compress_ratios` 첫 nonzero(4) 는 `idx_block` 으로 읽히고 built 값과 다르면 refuse 한다. 이 팩은 통과=일치.

## 3. 증상 (사용자 실측 서빙 로그)
```
loaded 34.5GiB 13.8s  cuda0=21.0GiB ram=13.5GiB
warning: the device-planned MoE tail is off: an expert format the kernels do not cover
kv 0.5/3.3GiB cuda0 elastic
s1 done pp=249/0c 0.6s tg=182 164.7t/s acc=90% end=stop hit=92.7% pcie=4.3%
thinking budget 24576 ...
  thinking repeated one token 256 times, ending it
  s1 done pp=18389/18386c tg=1293 359.1t/s acc=100% end=cancelled hit=100.0%
```
- 출력은 `!` 문자 더미. 사용자는 `!` 반복을 보고 Ctrl+C 로 껐다.
- `acc=100%`(MTP 드래프트 100% 수용), 디코드 350~368 t/s.
- spec=0 / kv fp16 / kv int8 모두 동일: `q4probe` 4런 전부 `n=32 uniq=20 maxrun=3 top=48`
  (토큰 48 = `!`). **spec=0 도 퇴행** → MTP/verify 가 아니라 타깃 모델 경로.
- `routed id out of range` 오류가 prefill 에서 간헐 발생(엔진 재시작 후 재현 안 됨).

## 4. 이미 검증한 것 (실측 패리티, 이 팩 지오메트리)
- **prefill 전문가 MMQ**: Q8_0/Q8_0, 256 토큰, 61 라우팅 전문가.
  mapped vs arithmetic scatter bitwise identical, per-expert vs grouped gather bitwise identical,
  MMQ vs CPU reference rel RMS 1.07e-02 (FP16 경로 5.13e-04) → 정상 수준. "prefill K-quant MMQ parity passed".
- **Q8_0 헤드 at n_in 2048**: `native_mmvq(8)` 와 `native_q8_0_mmvq_stream` 이 41,037 행에서
  bitwise identical, CPU reference 대비 max rel 1.37e-08 → 통과.
  참고: 플레인 헤드(`q80p_*`)는 `q80p_supported` 가 `n_in == 2560` 을 요구하므로 이 팩에선 꺼진다(엔진이 게이트함).
  내가 테스트를 n_in 2048 로 돌릴 때 플레인 커널을 직접 호출해 illegal memory access 가 났고,
  게이트를 존중하도록 테스트를 고쳐 재실행한 결과가 위의 통과다.
- PLE 리더는 `hd = tensor.shape[0]`(128) 로 행 폭/행 바이트를 런타임 계산한다(ngram.cpp:184-196) → 정적으로 정합.
- `native_gdn_step` 은 `shape.S != 128` 이면 throw. 이 팩의 GDN 은 h_k 16 / h_v 32 / conv 8192 → S=128 로 정합.
- `qsa_dec_attn_supported` 실패 시 `qsa_decode_attn_batch` 로 가는 폴백이 문서화돼 있다.
- MoE 디바이스 테일은 "formats the kernels do not cover" 로 **꺼져 있고** generic 디코드 경로를 탄다.

## 5. 아직 검증 못 한 것
- **디코드 grouped 전문가 at 2048x512, 256 experts, k=8**: `native_grouped_parity` 의 sweep 은
  512x256 / 2560x640 / 5120x2304 만 덮는다. 방금 `check(8, 8, 2048, 512)` 를 추가하고 박스에서 빌드/실행 중.
- `dec_moe_parity` 는 a3b 지오메트리에서 "formats NOT COVERED" 로 자기 게이트가 거부한다(테스트 하네스 한계).
- attention(heads 16 / kv 2 / head_dim 256), indexer(top_k 2048), rope(dimension_count 64, sections [11,11,10,0],
  mrope_interleaved), hc_lr 256, PLE ngram 해시(16 heads, heads_per_ngram 8, multipliers) 의 a3b 지오메트리 패리티.

## 6. 질문
1. 위 사실만으로 보면 퇴행 로그짓의 용의자 우선순위는? (내 생각: 디코드 전문가 generic 경로 > indexer/QSA >
   rope/mrope sections > PLE ngram 해시 > hc/gr. 근거를 각 항목마다 적어다오.)
2. **재빌드 없이** 국소화를 좁히는 실험을 순서대로 잡아다오. 현재 쓸 수 있는 엔진 플래그는
   `--spec`, `--kv {int8,q4_0,fp16}`, `--ple-io {ram,direct}`, `--ple-row-cache`, `--ple-inflight`,
   `--ple-delay-us`, `--degenerate-min`, `--degenerate-run`, `--grammar`, `--resident-experts`,
   `--expert-cache`, `--max-context`, `--expert-profile(-save)`, `--mmap-experts` 다.
   PLE 를 끄는 플래그는 없다. 이 조합으로 PLE / MTP / 전문가 티어 / QSA 를 분리할 수 있겠나?
3. `routed id out of range`(prefill) 는 라우터 산출 id 가 256 을 넘었다는 뜻인가?
   `expert_weights_norm=true`, `expert_used_count=8` 에서 라우터의 sigmoid/renorm 순서가
   Flash-Next 와 다르면 이 오류와 `!!!` 가 같은 원인일 수 있나?
4. head_dim 256 / heads 16 / kv 2 에서 shared-memory 타일이나 rope 테이블이 heads=24 가정은 아닌지,
   그리고 그걸 값싸게 확인하는 패리티 테스트 추가 방법이 있으면 코드로 적어다오.
5. 가장 결정적인 실험이 "greedy 256 토큰을 CPU 리퍼런스와 비교" 라면, 이 코드베이스에서 그걸 가장 싸게
   하는 경로(`basalt-bench --quality`, PPL/KLD 게이트)를 짚어다오.

답은 이 요청 마커(BRIDGE-REQ:a3b-degen-rootcause)를 포함한 블록으로, 항목별로 근거와 함께 줘.
