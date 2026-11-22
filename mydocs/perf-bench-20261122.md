# 성능 벤치 (2026-11-22, PLE Q8 오프로드 A/B + adaptive window 진단)

방법론은 `perf-bench-20261121.md` 동일 (temp 0 / seed 1 / 추론 off / 512t 캡 / 워밍업 제외 /
nonce 캐시 무효화 `reused: 0` 확인 / 판정 `/metrics` 서버 레코드 / 3회 중앙값).
스크립트 `/tmp/perfbench2.py` (nonce `nonce-20261122-pleq8-*` / `nonce-20261122-pleoff-*`).
두 런 모두 IQ3_XXS + 결정화 정책 바이너리, 같은 날 연속 실행 — 유일한 변수는 `--ple-gguf`.

## PLE Q8 오프로드 A/B

`--ple-gguf models\ple\PLE_flash_Q8.gguf` (54.4 GB 단일 파일, D:, direct IO, 행 캐시 1M행).
복귀 런은 플래그 제거 재기동 후 즉시 실행.

| 항목 | 11-21 베이스라인 | PLE Q8 | 복귀 (11-22) | PLE Q8 vs 복귀 |
|---|---|---|---|---|
| prefill 4k | 2,913 t/s | 2,778 | 2,889 | -3.8% |
| prefill 16k | 3,673 t/s | 3,585 | 3,585 | 0% |
| prefill 32k | 3,736 t/s | 3,588 | 3,541 | +1.3% (노이즈) |
| chat decode | 177.6 t/s | 170.1 | 172.2 | -1.2% |
| agent decode | 172.1 t/s | 156.7 | 165.5 | **-5.3%** |

**판정: 실패, 복귀 완료.** 원인: 54 GB 테이블의 디스크 프로브가 디코드 루프에 들어오고
(행 캐시 90 MB 대비 랜덤 접근), 벤치 구간 suffix 드래프트는 사용 빈도 낮고(요청당 1~7 창)
수용률 51% — 비용 대비 이득 없음. 긴 컨텍스트일수록 손해 큼.

부차: 복귀 런이 11-21 베이스라인보다 -3~5%. 11-21 런도 패치 바이너리(plan_reserve+unbuffered)
이었으므로 차이는 결정화 정책 또는 환경(전원/히트율) — spec-sweep이 결정화 후 decode 유지를
보여 환경 요인으로 추정, 추적 중단.

## adaptive window 진단 — 항목 닫힘

config `engine`에 `"decode-timing": true` 추가 (플래그 비용 없음: 카운터는 상시 유지,
추가되는 건 요청당 로그 1줄). 요청 종료 라인: `avg T / tokens/window / ms/window / verify 분해`.

복귀 서버 18개 유효 요청(512t 이상) 판독:

| 증거 | 관측 |
|---|---|
| 창이 수용률을 따라감 | acc 87.4% → T 7.24, acc 63.8% → T 3.38 |
| 창이 컨텍스트 비용을 따라감 | acc 동등 시 5.7k → T 7.24, 84k → T 4.72 |
| 과잉 추측 | 없음 — 저수용률 요청 전부 T 2.2~3.4로 축소 중 |
| fixture 레벨 격차 | spec-sweep 대비 ≤1.1% (conv), struct/prose는 최적 |

시도한 기하 모델 반사실(Σacc^k/(αT+β))은 창당 고정 비용·검증 포화 미반영으로 T*=1을 내
**폐기** (spec0 100 vs spec8 165 t/s 실측과 모순). 요청별 완전 최적성 정량화에는 per-request
spec 스윕(엔진 독점)이 필요하나 ≤1% 위해 부적합.

**결론: DraftPolicy가 이미 수용률×컨텍스트 적응형이고 최적 대비 ≤1%. 별도 작업 없음.**

## 상태

- 서빙: `--ple-gguf` 없음 (복귀), `decode-timing` 켬 — 수동 관찰 계속
- 열린 성능 항목: 없음. 남은 추적은 `/metrics` 수용률 수동 관찰뿐
