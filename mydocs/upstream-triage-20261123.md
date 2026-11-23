# 업스트림 basalt 0.3.2 → 0.5.6 이식 트리아지 (2026-11-23)

베이스 실측: adamant 트리에 `v0.3.2` 포함, `v0.3.3` 미포함 — 포크 베이스 0.3.2.
범위 커밋 819건(no-merges), 모델고유/문서/커뮤니티/Blackwell 전용 제외 후보 365건,
그중 adamant 심볼 대조(기존재 제외)로 남은 실제 후보만 아래에 정리.
업스트림 저장소: `~/study/ai/basalt` origin/main = `1e205ae8` (v0.5.6).

## 이식 규칙 (6f1615ac 교훈)

항목별 단독 cherry-pick → serve-swap + 디코드 레이트 A/B(`mydocs/serve-*.bat` + perfbench)
통과 후 머지. "수치 중립"만으로 배포 금지 — 조건부 성능 회귀는 Ada 실측만 잡는다.

## Tier A — 디코드/프리필 직결 (권장, 순서대로)

| # | 업스트림 커밋 | 내용 | 우리 관련성 |
|---|---|---|---|
| A1 | `25420d2d` (10-31) | kernels: IQ3_S/IQ3_XXS/IQ2_S CPU rows gather their grid rows where gathers are fast (#281) | 팩 IQ3_XXS + CPU 티어 = 디코드 병목. 최우선 |
| A2 | `0d6ce1e3` (11-05) | cpu: longer native multi-token row tasks on AVX2 (#255) | spec 창 × CPU 티어 행 작업 |
| A3 | `6370f0ba` (11-05) | decode: draft wait, JobRunner::join, adapt go-spin yield their core after 50 µs (#246) | CPU 과열 환경의 스핀 손실 |
| A4 | `97bf1f16` (11-16) + `d7558e4e` (11-17) | spec: suffix drafter 8-gram 인덱스 + reset이 채운 슬롯만 클리어 | 수용률 → 디코드 |
| A5 | `073937e5` (11-08) + `e7bd2d1a` (11-08) + `d7e3341f` (11-20) | spec: drafter chance 기반 창 선택 + 창 크기별 라운드 비용 스케일 + 사전 수용 판정 | 결정화(408e8373)의 후속. 최대 레버, 최대 변경 |
| A6 | `a728f193` (11-12) | qwen4exp: prompt read chunk별 다음 chunk n-gram 행 병행 워밍 | 프리필 파이프라인 |
| A7 | `bfe266fd` (11-20) | prefill: parallelize wide QSA threshold selection | QSA 우리 어텐션. sm_89 호환 확인 필요 |
| A8 | `ec341726` (11-09) | kernels: staged Q6_K kernel reads a warp's rows before their dots | 공유전문가 Q6_K 경로 |
| A9 | `62a77f53` (11-19) + `5d129446` (11-19) | core: expert tier give-away by per-expert lookup counts + PROBE adapt: displaced expert only in a fitting free slot (#330) | 어댑티브 티어 품질 |

## Tier B — 견고성/플랜 수정 (저위험, opportunist)

| 업스트림 커밋 | 내용 |
|---|---|
| `3ac46aad` (11-14) | core: RAM 예산이 free places를 못 남기면 이전처럼 유지 (#366) |
| `7bdb81ce` (11-12) | core: RAM 예산 전체 보완 시 prompt path lend region 유지 (#329) |
| `4039751f` (11-09) | serve: stdin reader thread가 runtime보다 먼저 종료 (#304) |
| `edd09ff3` (10-31) | ngram: 실패한 open이 내지 않은 read를 기다리지 않음 (#283) |

## Tier C — 대형 아키텍처 (별도 프로젝트 판단)

- batch rounds / parallel batching — 동시 요청 처리량. 현재 1슬롯 환경에선 후순위
- loader 일원화 (`load: one loader for every model` 계열)
- `platform: Windows CUDA host registration, with host VMM for the expert RAM (#297)` — 중위험

## 채용불가 (사유)

- FP4/FP8 prefill 제품군, TMA/MXFP8/2-CTA/NVFP4 — Blackwell(sm_120) 전용 (AGENTS.md)
- inkling2 / hy4flash / deepseek41 / maya — 타 모델 전용
- cgroup 가독(`platform: available_memory()` 등) — Linux 전용
- `platform: gather the windows of a prefetch ask` (`7a9cdd6b`) — 이식했으나 Ada 디코드 −15% 회귀, 리버트済み(`fec02ae2`)
