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

## GPT 리뷰 반영 + 실측 검증 (같은 날)

리뷰 원문 전문(근거·수치·표 전부): `upstream-triage-gpt-review-20261123.md`

검증된 정정:
- **A5 제외**: `d7e3341f` 호출부는 dense/deepseek41/hy4flash/adapter뿐 — qwen4exp 없음.
  chance 기반 창 선택은 우리 MTP 경로에 미적용. (결정화 408e8373 유지)
- **A1 게이트 충족**: CPU = Core Ultra 7 265K (Arrow Lake, AVX512-VNNI) + 우리 빌드
  `/arch:AVX512 -D__AVX512VNNI__=1` — gather 경로 활성 조건 성립.
- **A7 강등**: 발동 조건(max_blocks>33,792 ∧ nq>16 ∧ active_blocks≥4,608) — 4k/16k/32k
  벤치 전부 미발동, 135K+ 프롬프트 전용.
- **A9 분리**: `5d129446`은 안전성(레이어별 blob 크기 다른 UD 팩에서 오배치 방지) — 승격.
  `62a77f53`은 opt-in victim 정책 — 실험 항목.
- **누락 추가**: `948bebcf` (pool worker 수를 토폴로지 기반으로 — P/E 코어 혼재 265K 관련),
  `3ac46aad` 승격 사유: 업스트림 실측 free places 부족 시 decode 154→72 사례.

### 확정 실행 순서 (측정 우선순위, 포팅 승인은 게이트 통과 후에만)

상태 열이 유일한 진실 — 항목을 처리한 그 발에서 이 표를 갱신할 것 (전 재시작 시 이 파일부터 읽을 것).

| 순 | 커밋 | 항목 | 유형 | 상태 |
|---|---|---|---|---|
| 1 | `5d129446` | PROBE adapt: 맞는 크기 free slot만 | 안전성 | **머지됨 `434ce3d2`** — 그리디 256토큰 동일 PASS, 오프라인 레이트 117.1→119.3(+1.9%, 노이즈), serve 경로 미호출 확정(python `PROBE` 0건) |
| 2 | `0d6ce1e3` | AVX2 multi-token row task 12→8 | 속도 | **기각** — 페어 벤치(핫, 202.5W) c1 163.8/165.5 vs c2 163.2·164.7/165.1·165.4 = ±0.5% 노이즈. 그리디 동일·오프라인 +1.1%였으나 서빙 디코드는 GPU 지배로 CPU 경로 무관. 이 머신에 이득 없음 |
| 3 | `6370f0ba` | draft wait/JobRunner/adapt 스핀 50µs 후 yield | 속도 | **기각** — 그리디 동일 PASS, 오프라인 +0.8%. 핫 페어 c3 166.0·167.0/167.1·167.6 vs c1 163.8/165.5 = +1.3%이나, 동일 코드 리버트(167.1/168.0) vs c1 간 2%가 노이즈 바닥 → 이득 입증 불가 |
| 4 | `25420d2d` | IQ3_XXS CPU row gather (VNNI 확인됨) | 속도 | 대기 |
| 5 | `948bebcf` | pool worker 수 토폴로지 결정 | 속도 | 기각 (사용자 결정 2026-11-23) |
| 6 | `ec341726` | Q6_K staged kernel | 속도 | 대기 |
| 7 | `62a77f53` | victim 정책 (opt-in) | 실험 | **적용 불가** — 수정 대상 `expert_tier.*`/`tier_policy.hpp`가 adamant에 없음(전부 modify/delete 충돌). adamant 어댑티브 티어는 랭킹 기반(`tiers.cpp`)으로 재작성돼 LRU 슬롯 경로가 없음. 이식 불가, 아이디어 구현은 신규 기능 |
| 8 | `97bf1f16`+`d7558e4e` | suffix 8-gram (반복 프롬프트 시에만) | 조건부 | 대기 |
| 9 | `3ac46aad` | free places 예산 경계 | 견고성 | 대기 |
| 10 | `12e527e` | Windows Host VMM | 보류 | 대기 |
| — | `bfe266fd` | QSA wide threshold (135K+ 전용) | 강등 | 보류 |
| — | A5 3종 (`073937e5`+`e7bd2d1a`+`d7e3341f`) | qwen4exp 호출부 없음 | 제외 | 제외 |

처리 기록 형식: 상태는 `대기/진행중/머지됨(커밋)/기각(사유)/보류` + 판정 줄에
chat·agent 디코드 중앙값 A/B 수치(202.5 W 명시)를 남긴다. 업스트림 소스는 `~/study/ai/basalt`
(`git show <hash>`), 이식 규칙과 게이트는 위 §.

### 게이트 규칙 (채택)

선별: 3회 중앙값 스캐닝. 판정: **페어 5회 이상 교차 실행**(같은 프로필·설정에서 기준/후보를
번갈아), 상대 변화율 중앙값 + 기준선 MAD로 노이즈 산출. 통과 = 디코드(chat/agent) 중앙값
−1% 이내 ∧ 프리필 −2% 이내 ∧ OOM/크래시 0 ∧ 그리디 동일. "개선" 인정 = 개선 ≥ 2% 또는
노이즈 2배 초과. 후보별 추가 지표: A1/A2=CPU 전문가 처리량·worker, A3=창 사이 GPU idle,
A4=suffix 매치 길이·수용/창, A9=히트율·스왑수, VMM=pin량·fallback·PCIe.
