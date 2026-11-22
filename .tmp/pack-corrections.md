# BRIDGE-REQ: corrections-revised-priorities

## 1. 네 목록에 이미 끝난 항목이 있다 — 실측 확정 사실 (2026-11-21)

### 이미 실행·폐기 (재시도 없음)
- **gu2.cuh +44줄 (네 3번)**: 구조 판정 완료 — 그 변경은 **PDL 전용**이고 PDL은 `pdl.hpp`에서 `__CUDA_ARCH__>=900` 가드 내부. sm_89에서는 물리적으로 실행 경로가 없어 **이득 0, 제외 권고 확정**. microbench조차 의미가 없는 구조적 기각.
- **kDecMaxT 8→16 (네 4번)**: **컴파일 전용 실측으로 기각** — 기능 이득 없음 + 핫 디코드 경로 occupancy −25%, 레지스터 스플, 공유메모리 +10.7KB/블록. 실행 게이트 불필요 판정, 미채택 확정.

### 이미 실행·통과 (채택 대기, 커밋만 남음)
- **plan_reserve**: 패치(4파일 52줄) + 전체 빌드 + 스트레스 실행 게이트 통과. 워킹셋 40.9→35.6GB, 가용 31.3→36.9GB, `RAM low` 가드 미발화.
- **unbuffered**: 패치(3파일 197줄) + `test_unbuffered_descriptor()` 실행 통과(8 동시 리더·short final·EOF·비정렬 거부) + 엔진 실측 통과(2.30→4.91 GB/s, 로딩 35→25s).
- **A/B 게이트 (네 1번)는 이미 돌렸다**: ctest **171/173** — 실패 2건 모두 패치 무관 기존 Windows 문제(`file_expert_repin_test`의 device_alias 단정 = Linux UVA 전제, `gdn_head_split_parity` 0xc0000409 = Windows CI가 GPU 테스트 미실행이던 기존 문제).
- **A/B에서 남은 것 2개뿐**: (a) 일반 모드에서 패치 런이 VRAM +246MiB·WS +3GB — 단일 표본, 재확인 필요. (b) 대형 팩 Cold/Warm 로딩 시간·Peak RAM 공식 측정.

### 이미 구조 분석으로 제외 확정 (재논의 불요)
peer GPU 전부, `gpu_select` 재작성(sm_120 게이트 — 4090 거부), `core::ExpertTier`(~3,600줄, Qwen3.8 미연결), dense 엔진, cgroup, hy4flash/deepseek41/qwen35 전용, 아키텍처 가드 확인 커널(gdn_window·window_gemm·prefill_fp4·dense_ops), Qwen3.8 미연결 커널(gqa_attn·router·mhc 등). upstream main은 사실상 Blackwell 전용 빌드(sm_120 아니면 FATAL_ERROR).

### 이미 존재하는 Phase 계획 (내 포팅 계획 §7, GPT 검수 반영본)
Phase 0 사전검증(0-5 `exact_slots` CLI 의미 확정 포함) → Phase 1 plan_reserve → Phase 2 exact_slots → Phase 3 DXGI pin 예산(P1) → Phase 4 Windows 크래시 핸들러 → Phase 5 budget_lend_room → Phase 6 host VMM(P2) → Phase 3권 CPU: spin_wait(P2)·kTasksPerThreadAvx2(P2)·tier_policy victim(P2)·pool park(P2) — 전부 실측 후 승격 원칙. DXGI가 unbuffered보다 앞이었다는 점도 검수에서 이미 반영됨.

## 2. 요청

위 사실을 반영해 **수정된 우선순위 목록**을 다시 뽑아줘. 조건은 이전과 동일(각 항목 목표/예상 이득/비용·리스크/검증, sm_89·sm_86 범위, 성능-목표는 실측 개선 없으면 미채택). 추가 조건:
- 폐기 확정(gu2, kDecMaxT)과 제외 목록은 목록에 넣지 말 것.
- "커밋만 남은 것", "재확인만 남은 것", "Phase 계획대로 진행할 것"을 구분할 것.
- IQ3_XXS 품질 검증(네 2번)과 MTP(네 5번)는 유효한 신규 항목으로 유지 가능한지 판단할 것.
- 답하지 말고 수정 목록만: 순위대로 번호 매긴 항목 목록.
