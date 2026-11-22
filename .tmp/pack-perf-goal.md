# BRIDGE-REQ: perf-goal-priorities

## 0. 목표 선언 (이번 목록의 1순위 기준)

**우리의 목표는 성능 개선(prefill t/s·decode t/s·로딩 시간)이다.** 성능 개선 여지가 있는 방법이면 분석 집합 밖이든 안이든 시도 대상으로 삼는다. 단 채택 기준은 기존 원칙 유지: **실측 개선 없으면 미채택**, parity test + `--quality` 게이트 통과 필수. "분석 대상에 없다"는 이유로 패스하지 않는다 — 대신 그 항목엔 "미분석, 먼저 diff/현황 분석" 단계를 붙여라.

## 1. 커밋 사실 (2026-11-22 확정) — 목록에서 제외

- 브랜치 `mem/plan-reserve-unbuffered` (origin push됨): `078ac432` `load: plan the RAM tier against reserve plus post-plan host bytes` (4파일 +13/−3), `8577a94f` `platform: unbuffered reads on Windows` (3파일 +94/−19, 테스트 포함).
- main: `ea32de57` 벤치 문서, `311ee02f` 상태 문서.
- 잔업 2건(회귀 확인 성격): 일반 모드 VRAM +246MiB·WS +3GB 단일표본 재현 확인, 대형 팩 Cold/Warm 로딩·Peak RAM 공식 측정.

## 2. newly 실측 사실: MTP는 이미 활성 — 성능 항목으로 승격

방금 프로브(r_0086): 엔진 기본값이 pack drafter speculation window 8, **drafts_offered 1125 / accepted 802 = 수용률 71.3%, forward 패스당 ~3.1토큰**. 어제 벤치 decode 139~177 t/s는 이미 MTP 포함 수치.
- 산수 상한: 수용률 71→85%면 디코드 **+13% 수준** — 퀀트급은 아니지만 유효한 개선폭.
- 개선 레버: 수용률(drafter 품질·tree speculation), draft 비용, window 크기, 조건부 speculation(conditional.cpp 존재).
- upstream의 MTP 변경은 **미분석** — 최적화 전에 diff 분석 단계 필요.

## 3. IQ3_XXS 품질 검증도 복귀

목표가 성능이면 IQ3_XXS의 **+17~27% 디코드가 현재까지 실측된 최대 성능 개선**이고, 품질 검증은 그 채택 게이트다. 패스 철회.

## 4. 분석 집합 항목 (유효하게 유지)

unbuffered 회귀 확인 2건, exact_slots(Phase 0-5→2), DXGI pin 예산, Windows 크래시 핸들러(성능 아님·진단 — 순위는 낮게), budget_lend_room, host VMM, CPU/디코드 4종(spin_wait·kTasksPerThreadAvx2·pool park·tier_policy victim), upstream 추가 발굴(지속), 보류 항목들(단일 패스 로더, elastic KV tail, mid_chain/attn_chain 미확인, C9, C10), Phase 0 나머지.

## 5. 요청

**성능 개선 기대치를 1순위 정렬 기준으로** 삼아 최종 우선순위 목록을 뽑아줘:
- 각 항목: 목표 / **기대 성능 이득(수치 또는 범위 + 근거 신뢰도: 실측/산수/미지)** / 비용·리스크 / 검증 방법 / (미분석 항목이면) 선행 분석 단계.
- 성능 이득 근거 없는 항목(크래시 핸들러 등)은 목록 하단에 "비성능 지원 항목"으로 분리.
- 조건: sm_89·sm_86, 서버 유휴 시간 제약, 성능-목표는 실측 개선 없으면 미채택.
- 답하지 말고 최종 목록만: 순위대로 번호 매긴 항목 목록.
