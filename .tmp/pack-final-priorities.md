# BRIDGE-REQ: final-priorities-committed

## 1. 커밋 사실 (2026-11-22 확정)

네 1·2번이던 것들이 **커밋·push 완료**됐다. 목록에서 제외해라.
- 브랜치 `mem/plan-reserve-unbuffered` (origin = crazrain/adamant에 push됨):
  - `078ac432` `load: plan the RAM tier against reserve plus post-plan host bytes` (4파일 +13/−3)
  - `8577a94f` `platform: unbuffered reads on Windows` (3파일 +94/−19, `test_unbuffered_descriptor` 포함)
- main: `ea32de57` 벤치 결과 문서, `311ee02f` 상태 문서 정정.
- 커밋 후 회귀 확인 성격의 잔업 2건만 남음 (D-2 후속으로 유효): 일반 모드 VRAM +246MiB·WS +3GB 단일표본 재현 확인, 대형 팩 Cold/Warm 로딩·Peak RAM 공식 측정.

## 2. 패스 지시

네 목록 중 **내 소스 분석 대상(상류 diff 기반 포팅 후보 집합)에 없는 것은 패스**한다:
- **IQ3_XXS 품질 검증·운영 양자화 선정 (네 3번)** — 패스. 양자화 운영/품질 영역이고 포팅 후보 집합 밖.
- **MTP 경로 최적화 (네 5번)** — 패스. MTP upstream 변경은 분석한 적 없는 미지의 영역이라 이번 목록에서 다루지 않는다.

## 3. 분석 집합에 있는데 네 목록에 빠진 것 (포함해서 순위에 넣어라)

- **보류 항목들**: 단일 패스 로더 `core::LoadPlan`+`place_start`(899줄, 전 파일 충돌 — 장기 유지보수 부채로 관리 중), elastic KV tail RAM 유지(upstream이 결론을 뒤집은 항목 — 의도 확인 필요), `mid_chain.cu`·`attn_chain_kernel.cuh`·`attn_chain_bound.cuh`(sm_89 실행 가능 여부 미확인 — §9-6 검증 후 재분류), C9 `prefill::cpu_take`(hy4flash용 확인), C10 ExpertTier `start_cpu/finish_cpu` 오버랩(qwen4exp 미사용 확인).
- **Phase 0 사전검증 0-1~0-4** (exact_slots의 0-5 외 나머지 검증들).

## 4. 요청

이 조건들로 **최종 우선순위 목록**을 다시 뽑아줘:
- 대상: unbuffered 커밋 후속 회귀 확인 2건, exact_slots(Phase 0-5→2), DXGI pin 예산(Phase 3), Windows 크래시 핸들러(Phase 4), budget_lend_room(Phase 5), host VMM(Phase 6), CPU/디코드 4종(spin_wait·kTasksPerThreadAvx2·pool park·tier_policy victim, 각각 독립 패치·실측 후 승격), upstream 추가 후보 발굴(지속), 위 보류/미확인 항목들의 검증 또는 유지 판단, Phase 0 나머지.
- 조건 동일: 각 항목 목표/예상 이득/비용·리스크/검증, sm_89·sm_86, 성능-목표는 실측 개선 없으면 미채택, 서버 유휴 시간 제약(측정 작업은 서버가 비는 시점).
- 답하지 말고 최종 목록만: 순위대로 번호 매긴 항목 목록.
