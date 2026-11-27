# 성능 벤치 2026-11-28 (IQ3_S, 4090 202.5W)

절차: `perf-bench` 스킬 / `mydocs/perfbench.py`, 방법론 원문 [perf-bench-20261121.md](perf-bench-20261121.md).

조건: 모델 `models\Swift-1.5-FN-GSQ-RCO-IQ3_S-V2.basalt` (quant **IQ3_S**), config
`swift-iq3-s.config`, 엔진 `0.2.1` 커밋 `113ac15ec3-dirty`. `--ple-*` 플래그 없음
(direct IO, 행 캐시 1M행 ≈ 90 MB) — 11-22/11-23 기준선과 같은 PLE 조건.
`--kv int8` (`kv_resident 0`), `context 262144`, expert_slots 8,687 / expert_cache
16,893 MiB(VRAM), ram_experts 39,769 MiB, `vram_free` 540 MiB, `pcie_frac 0.55`,
spec 8 / mtp_max 8 / lookup 3, pool_workers 13.
GPU RTX 4090 **power limit 202.5 W** (sm 2835 MHz, mem 10751 MHz, PCIe gen4 x16).
태그 `20261128-iq3s` (r_0012–r_0029). 전 유효 런 `reused: 0`·`reasoning_tokens: 0`.

## 결과 (3회 중앙값, /metrics 서버 레코드)

| 항목 | t/s (min–max) | 11-22 기준선 (IQ3_XXS) | Δ | 11-23 iq3 (IQ3_XXS 100W) | Δ |
|---|---|---|---|---|---|
| prefill 4k | 3,125 (2,744–3,136) | 2,889 | **+8.2%** | 2,920 | +7.0% |
| prefill 16k | 3,655 (3,347–3,740) | 3,585 | +2.0% | 3,706 | −1.4% |
| prefill 32k | 3,680 (3,656–3,722) | 3,541 | +3.9% | 3,636 | +1.2% |
| chat decode (43t→512t) | 171.5 (170.5–172.7) | 172.2 | −0.4% | 173.8 | −1.3% |
| agent decode (34,077t→512t) | 173.4 (172.9–173.8) | 165.5 | **+4.8%** | 172.0 | +0.8% |

**판정: IQ3_S는 IQ3_XXS와 처리량이 노이즈 범위(±4%) 내 동일.** 디코딩은 171.5/173.4 t/s로
기준선과 사실상 같고, 프리필은 16k/32k가 ±1.5% 안쪽. 유일한 범위 밖은 prefill 4k +7~8%.
즉 이 티어 구성에서 IQ3_S의 추가 비트는 처리량 비용을 내지 않는다.

**비교는 두 변수가 함께 바뀌 있다 — Δ를 IQ3_S 단독 효과로 읽지 말 것.** 기준선(11-22)은
IQ3_XXS이고 11-23 iq3 런은 **4090 100 W**에서 측정됐다. 오늘은 **202.5 W**로, 전력 리밋이
2배다. 11-23 열(같은 PLE 조건, IQ3_XXS, 100 W)과의 Δ가 IQ3_S 효과에 더 가깝고, 그 열 대비
전 항목 ±7% 이내(4k 제외 ±1.5%)다. IQ3_S 단독 효과는 100 W에서 재측정해야 분리된다.

## 각주

- prefill_4k run1(r_0012) 2,744 t/s: 워밍업 직후 첫 실런 콜드. run2·3이 3,125/3,136으로
  수렴해 중앙값은 콜드의 영향 없음.
- prefill_16k run3(r_0018): 클라이언트 wall 14.66s vs ttft 4.42s — 큐/스트리밍 대기 팽창.
  서버 프리필 3,655 t/s는 정상 범위, `hit_rate` 0.708로 하락(동시 트래픽 정황). 중앙값 무영향.
- prefill_32k run1(r_0020) wall 17.89s / run2(r_0022) wall 19.74s vs ttft 9.2~9.4s — wall만
  팽창(외부 간섭). 서버 프리필 3,680/3,722 t/s가 run3(3,656)와 일치해 판정 무영향.
  이 구간 `/metrics` 레코드 간격에 간섭이 섞였다.
- chat decode run1(r_0024) `prefill_tps` 88: 프롬프트 43t로 분모가 작아 무의미한 값
  (항목 판정에서 프리필은 쓰지 않는다). ttft 0.52s로 콜드, decode 170.5 t/s로 3런 중 최저.
- agent decode 전 런 wall 12.10–12.18s 일관, `hit_rate` 0.878–0.895 — 간섭 없는 깨끗한 구간.
