# 성능 벤치 2026-12-08 (Qwen4-35B-A3B NVFP4, 4090 202.5W)

절차: `perf-bench` 스킬 / `mydocs/perfbench.py`, 방법론 원문 [perf-bench-20261121.md](perf-bench-20261121.md).

조건: 모델 `models\Qwen4-35B-A3B-Heretic-v3-KO-Gate-NVFP4-Q8-PLE_IQ4_NL.basalt` (NVFP4 experts + Q8 + PLE IQ4_NL),
config `qwen4-35b-a3b-nvfp4.config`, 엔진 `0.2.1` 커밋 `a93321b0c`(dirty: `CMakeLists.txt` + 프로파일),
exe `basalt.pr58.exe`(12-07 09:17 빌드, 124.16 MB).
플래그: `--kv int8`(`kv_resident 0`), `context 262144`, `--grammar on`(기본값), spec 8 / mtp_max 8 /
lookup 3(`--spec` 없음 = 기본), `--vram-reserve-mib 1536`, **`--ram-reserve-mib` 없음**(오늘 제거),
`--prefill-cpu-share 0.5`, `--degenerate-min 512 --degenerate-run 128`, 프로파일 40x256(+save),
conversation cache 256 MiB·8 슬롯·16,384 토큰(디스크 65,536 MiB).
메트릭: expert_slots 10,240 / expert_cache 17,282 MiB(전 슬롯 primary), `vram_free 2,300`,
arena·ram_experts 8,245 MiB, `pcie_frac 0.55`, pool_workers 13, `tail_role_token -1`.
GPU RTX 4090 **power limit 202.5 W** (sm 2850 MHz, mem 10751 MHz, PCIe gen4).
태그 `20261208-nvfp4` (r_0014–r_0029). 전 유효 런 `reused: 0`·`reasoning_tokens: 0`·`hit_rate: null`.

## 결과 (3회 중앙값, /metrics 서버 레코드)

| 항목 | t/s (min–max) | 12-07 기준선 (Q8_0, res1536) | Δ | 11-28 기준선 (IQ3_S) | Δ |
|---|---|---|---|---|---|
| prefill 4k | 6,281 (5,005–6,315) | 5,640 (3,716–5,647) | **+11.4%** | 3,125 | +101% |
| prefill 16k | 6,319 (5,425–6,338) | 6,252 (5,158–6,264) | +1.1% | 3,655 | +73% |
| prefill 32k | 6,158 (6,155–6,319) | 6,177 (6,150–6,339) | −0.3% | 3,680 | +67% |
| chat decode (54t→512t) | 148.4 (148.0–148.8) | 166.6 (166.4–167.0) | **−10.9%** | 171.5 | −13.5% |
| agent decode (34,170t→512t) | 149.3 (149.1–149.5) | 165.7 (165.2–166.1) | **−9.9%** | 173.4 | −13.9% |

**판정: NVFP4 팩의 첫 기준선.** Q8_0 기준선(12-07 res1536: 리저브 1536·kv int8·context 262144·
spec 8 동일) 대비 프리필은 비슷(16k/32k ±1%, 4k +11%), 디코드는 **−10~−11%**. 함께 바뀐 것은
팩(NVFP4 experts + PLE IQ4_NL: 슬롯 블롭 3.19→1.69 MiB, 슬롯 5,651→10,240)과 ram-reserve
제거다 — Δ를 NVFP4 단독 효과로 읽지 말 것. IQ3_S 대비로는 프리필 +67~101%, 디코드 −14%.
디코드는 항목 불문 147.5–149.5로 평탄: 캐시 미스·지연이 디코드 타이밍에 안 번진다. 이 표가
NVFP4 기준선이고, 12-07 열이 포트(tail / 8-gram / PLE 해시) A/B의 동명 모델 기준선이 된다.

## Shape (per-shape 디스패처, `20261208-shape`)

조건: 위와 동일(config·플래그·GPU 202.5W). 엔진 `0.2.1` 커밋 `6ea096a0`(`ce2c40f11` 위 31커밋:
per-shape 디스패처 + 로드/검증/프롬프트의 shape 반영 + 비전 지오메트리), exe `bin\basalt.shape.exe`
(12-08 11:05 빌드, 128.3 MB). 태그 `20261208-shape`(r_0008–r_0025).

| 항목 | t/s (min–max) | NVFP4 기준선 (`20261208-nvfp4`) | Δ |
|---|---|---|---|
| prefill 4k | 5,205 (4,479–6,346) | 6,281 (5,005–6,315) | −17.1% |
| prefill 16k | 6,434 (5,377–6,448) | 6,319 (5,425–6,338) | +1.8% |
| prefill 32k | 6,364 (6,228–6,399) | 6,158 (6,155–6,319) | +3.3% |
| chat decode (52t→512t) | 168.2 (165.6–170.7) | 148.4 (148.0–148.8) | **+13.3%** |
| agent decode (34,176t→512t) | 173.7 (172.3–175.2) | 149.3 (149.1–149.5) | **+16.3%** |

**판정: 디코드 +13~16%.** per-shape 디스패처(퓨즈드 리드의 lr 256, MoE 폭) 효과로 읽는다.
프리필은 평탄~+3%(4k는 콜드 수렴 중견값: 각주). 유효 런 전수 `reused: 0`·`reasoning_tokens: 0`·
`hit_rate: null`.

## 재시작 후 (`20261208-shape2`, 요청 에러 로그가 들어간 래퍼)

조건: 위와 동일. 래퍼 재시작(`8360ec766` 반영), 엔진 `6ea096a0` 재로드. 태그 `20261208-shape2`
(r_0015–r_0029). 전 유효 런 `reused: 0`·`reasoning_tokens: 0`·`hit_rate: null`.

| 항목 | t/s (min–max) | Shape (`20261208-shape`) | Δ |
|---|---|---|---|
| prefill 4k | 6,268 (4,825–6,292) | 5,205 (4,479–6,346) | +20.4%(워밍 대 워밍 −1%) |
| prefill 16k | 6,344 (5,301–6,353) | 6,434 (5,377–6,448) | −1.4% |
| prefill 32k | 6,231 (6,210–6,328) | 6,364 (6,228–6,399) | −2.1% |
| chat decode (53t→512t) | 170.7 (169.3–171.7) | 168.2 (165.6–170.7) | +1.5% |
| agent decode (34,177t→512t) | 173.4 (172.7–174.2) | 173.7 (172.3–175.2) | −0.2% |

**판정: 재시작 후에도 동일 밴드.** 디코드는 shape 런의 밴드 안(chat +1.5%, agent −0.2% = 노이즈).
4k 재측정이 깨끗하다: 워밍 값 6,268–6,292가 16k/32k(6,231–6,344)와 동급 밴드 → 프리필은
깊이 무관 평탄(shape 절 각주의 미결 항목 해소). run1(4,825 / 5,301)은 로드 직후 첫 요청
콜드가 또 반복됐고 중앙값에는 영향 없다.

## 각주

- prefill_4k run1(r_0015) 5,005 / 16k run1(r_0018) 5,425: 워밍업 직후 첫 실런 콜드(ttft 0.86 / 2.96s).
  run2·3이 6,281–6,338로 수렴해 중앙값은 콜드의 영향 없음.
- chat decode `prefill_tps` 184–368: 프롬프트 54t로 분모가 작아 무의미한 값(항목 판정에서 프리필은 쓰지 않는다).
- `hit_rate` 전 런 null: 레코드가 필드를 안 채운다. `expert_slots_primary 10,240 = expert_slots`로
  슬롯 전량이 VRAM 티어(11-28은 8,687 슬롯 + RAM 티어 → 0.878–0.895). 컨트롤러 사전값 0.55는
  `include/basalt/spec/controller.hpp:28`.
- agent decode wall 8.56–8.81s = ttft 5.4–5.6s + 512/149 ≈ 3.4s: 간섭 없음. decode 149.1–149.5로
  3런 상승(전문가 캐시 충전 형태, 11-28 각주와 동일).
- 동명 모델 레이스 실측(12-05/06, 다른 하네스·exe): decode 113.7 t/s(spec 수락 64%). 오늘의
  149.3은 추론 off·perfbench 조건 — 직접 비교가 아니다.
- 12-07 기준선 출처: `a3b-tail` 브랜치의 `mydocs/perf-bench-20261207.md`(res1536 절, 태그
  `20261207-a3b-r2`·`20261207-a3b-res1536`) — 지금 브랜치 트리에 없는 문서다. IQ3_XXS(11-22)
  열은 지시대로 표에서 뺐다.
- 12-07 res1536의 `hit_rate`: chat 0.945–0.953, agent 0.955–0.971; 오늘 전 런 null(전 슬롯
  primary). 슬롯 블롭: 18,012/5,651 = 3.19 MiB(Q8_0) → 17,282/10,240 = 1.69 MiB(NVFP4).
- 12-07 r2(리저브 6000)의 디코드 120.5/122.9 — 리저브 효과가 Q8_0에서도 재현된다. 오늘 config는 1536.
- `20261208-shape` prefill_4k: run1 4,479(콜드)·run2 5,205·run3 6,346 — 중앙값이 run2에 걸림.
  워밍 값은 6,346–6,434(16k/32k와 동급): 4k만 재야 비교가 된다.
- `20261208-shape` 서버 warn: "the device-planned MoE tail is off: every expert is resident" —
  슬롯 전량 primary(10,240)라 플랜할 것이 없음. NVFP4 표의 warn 이유("an expert format the kernels
  do not cover")와 다른 문장일 뿐, 두 exe 다 tail은 꺼진 상태.
- agent decode의 `prefill_tps` 6,187–6,353 = 32k 항목과 동급(간섭 없음).
- `20261208-shape2` run1(r_0015) 4,825 / 16k run1(r_0018) 5,301: 재시작 직후 첫 요청이 콜드
  (ttft 0.89 / 3.03s). run2·3이 6,210–6,353으로 수렴.
- 4k 행의 Δ는 중앙값 대 중앙값: shape 중앙값이 콜드 run2에 걸려 있었으므로 워밍 대 워밍
  (6,346 → 6,268–6,292)로는 −1%.