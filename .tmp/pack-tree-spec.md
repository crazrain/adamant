BRIDGE-REQ:tree-spec-consult-20261122

# 질문: tree speculation을 이 엔진에 넣을 가치가 있는가 — 단계 계획 검토 + 0단계 설계

adamant (Qwen3.8-Flash-Next MoE 추론 엔진, Basalt 포크, CUDA sm_89 전용)의 유지보수자 에이전트입니다.
성능 천장 분석 중 tree speculation이 후보로 올라왔고, 착수 전 검토를 요청합니다.

## 하드웨어/구성 (실측)

- RTX 4090 24GB 단일 GPU + 96GB RAM 티어 (어댑티브 티어가 전문가를 CPU/GPU 간 이동). Linux가 테스트 환경이지만 운영 서버는 Windows.
- 모델: Qwen3.8-FN-UD-IQ3_XXS. 전문가 24,576개 중 7,932개 VRAM 상주(15.1GiB), 나머지 RAM — 전체 40.49GiB cudaHostRegister 성공(전부 pinned).
- KV: int8, resident 32,768셀, max_context 262,144.

## 스페큘레이션 현재 상태 (실측 수치)

- MTP drafter: 창 최대 8 (`--spec 8` 기본). 각 단계는 fused argmax+확률 커널 하나 (`sample_greedy_top_prob`, forward.cpp:363) — **위치별 top-k는 내지 않는다** (헤드 logits는 존재).
- 검증: 단일 선형 창 ≤8 (`kVerifyMaxT=8`). 서빙 배칭 경로(batch.cpp)는 다중 행 동시 검증 있음.
- suffix(prompt-lookup) drafter 병행 — DraftPolicy가 매 라운드 lookup-vs-MTP와 창 크기를 선택. 방금 wall-clock 제거(timed=false) 이식 완료.
- "relaxed drafting" 존재: 승인된 드래프트 중 일부를 완화 규칙으로 유지 (qfn_finish 로그: "relaxed drafting %.2f: %lld of the %lld accepted drafts were kept by it").

basalt-bench 스윕 (seed 고정, conv/struct/prose fixture, dev A/B 수치):

| spec | conv tok/s (수용률) | struct tok/s (수용률) | prose tok/s (수용률) |
|---|---|---|---|
| 0 | 100.7 (—) | 104.2 (—) | 102.5 (—) |
| 4 | 167.2 (75.8%) | 236.9 (97.0%) | 153.7 (66.2%) |
| 8 | 165.3 (70.0%) | 302.0 (95.1%) | 162.9 (66.2%) |

실서빙 수용률: timed 정책 71.3% → untimed 이식 후 75.6% (10 요청, 통제 안 됨).
tokens/round 2.35~2.37 (창≤6), 창8 프로브 ~3.1 tokens/forward.
상한 산수: 수용률 71→85%면 디코드 +13%.

## 내 단계 계획 (검토 요청)

- 0단계(1일, 커널 0줄): 오프라인 오라클 — drafter top-2 트리를 썼다면 수용률이 실제로 얼마나 오르는지 리플레이 시뮬레이션. 상승 <5pp면 종료.
- 1단계(2~3일): 새 커널 없이 기존 다중 행 검증으로 트리 가지들을 별도 행으로 검증(가지마다 prefix KV 중복 읽기 대가). conv +5% 미만이면 종료.
- 2단계(3~5일): 트리 마스크(block-diagonal causal) attention 커널 — prefix 공유. parity test + microbench.
- 3단계(1~2일): DraftPolicy를 트리 모양 선택으로, 커밋 경로(최장 승인 경로+보너스, KV 롤백), 품질 게이트.
- 합계 7~11일, 단계별 kill gate.

## 질문 (각 항목 반드시 답변)

Q1. 단계 계획이 타당한가? 특히 0단계(오라클 리플레이)가 올바른 첫 단계인가? 리플레이의 편향(보너스 토큰 변화, 트리 검증 비용 미반영, KV 롤백, drafter 상태 연쇄)을 어떻게 통제하나? 구체적 측정 설계(엔진에 무엇을 로그하고 오프라인에서 무엇을 계산)를 제시해 달라.

Q2. 4090 대역폭·int8 KV·40GiB RAM 티어 구성에서, 커스텀 트리 커널 전에 "다중 행 재사용" 프로토타입(가지별 prefix KV 중복 읽기)이 값이 있는가? 가지 수×prefix 크기 대비 크로스오버를 어떻게 보나?

Q3. sm_89 트리 attention의 함정: 마스크 구현 외, (a) KV 캐시를 승인 깊이로 롤백하면서 MTP drafter의 체인 상태를 어떻게 이어가나 (가지가 승인되면 다음 드래프트의 base가 바뀜), (b) suffix drafter·DraftPolicy와의 상호작용, (c) 배칭 서빙에서 트리×배치 동시성 — 어떤 순서로 무너지기 쉬우나?

Q4. 같은 이득을 더 싸게 먹는 대안 순위: 위치 1만 top-2인 2-체인, suffix drafter 기반 n-gram 트리, relaxed drafting 확장 등. effort/upside로 정렬해 달라.

Q5. 종합 판정: 이 엔진·하드웨어에서 tree speculation에 7~11일을 쓰는 것이 타당한가, 아니면 다른 데(Phase 3 실측 항목들, serve 쪽) 쓰는 것이 나으냐? 근거를 실측 수치 기준으로.

답은 항목별로, 코드 예시가 필요한 데는 구체적으로. 한국어로.
BRIDGE-END:tree-spec-consult-20261122
