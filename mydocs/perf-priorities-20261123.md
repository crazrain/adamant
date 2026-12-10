# 성능 개선 우선순위 목록 + 진행 (2026-11-23)

원문: GPT 답 `.tmp/gpt-answer4.md` (팩 `pack-perf-goal`, 11-23 09:45). 이 문서가 진행 추적의 정본.
판정 근거 문서: [upstream-porting-plan.md](upstream-porting-plan.md) · [upstream-apply-first.md](upstream-apply-first.md) · [perf-bench-20261123.md](perf-bench-20261123.md)

| # | 항목 | 상태 (11-23) | 근거 |
|---|---|---|---|
| 1 | IQ3_XXS 품질 검증·운영 선정 | **진행** — 성능 실측 완료(iq3 기본 서빙, kv0 agent 178.5), GPT 권고 "IQ3 기본 통일" 확정(96GiB 재확인 포함). 남은 것: `--quality` PPL/KLD + 한국어·코드·장문 평가 | perf-bench-20261123, `.tmp/gpt-iq34-v2-answer.md` |
| 2 | Unbuffered Reads 최종 검증 | **완료** — 커밋 `8577a94f`+머지, 읽기 2.30→4.91 GB/s·로딩 35→25s, 서빙 실측 ≥3,700 MB/s, 그레디 A/B 256/256 동일. Cold/Warm 공식 측정 생략(근거 충분) | apply-first 작업4 |
| 3 | MTP 성능 최적화 | **선행 분석 완료, 실험 미착수** — upstream MTP 분석(`mtp-upstream-analysis.md`), tree-spec 0단계 오라클 설계 승인(`.tmp/gpt-tree-answer.md`). 수용률 실측 72~82%(11-23 iq4 런) | mtp-upstream-analysis |
| 4 | 미결 CUDA hot-path (sampler/iq_kernels/native_mmvq/head_proxy) | **diff 분류 완료, 채택 없음** | plan §0-4 |
| 5 | Elastic KV Tail RAM 정책 | **부분** — 오늘 `vram-elastic: false`+`kv-resident: 0`가 프로덕션 config로 확정(iq4 −37% 회귀 원인 + prefill OOM 해결). upstream의 RAM-copy 결론 반전 분석은 미착수 | perf-bench-20261123 |
| 6 | Mid-chain/Attention chain 커널 | **보류** — sm_89 실행 가능 여부 미확인, §9-6 검증 후 재분류 | plan §3 |
| 7 | CPU offload `kTasksPerThreadAvx2` | **P2 보류** — 수치 없음 | plan C2 |
| 8 | Tier policy victim | **P2 보류** — victim 알고리즘만 독립 평가 가능(A-2), upstream 상수 sm_89 재튜닝 필수 | plan A-2 |
| 9 | Budget lend room | **미착수** — #342/#366 회귀 원인 확인이 선행 | plan D |
| 10 | Spin wait | **P2 보류** — 신규 헤더 ABSENT, 역효과 위험 | plan C4 |
| 11 | Pool park | **P2 보류** — Qwen3.8 NVFP4 중립 실측(8.06→7.96) | plan C1 |
| 12 | DXGI pin budget | **미착수** — Phase 1-3으로 unbuffered보다 앞 순서였으나 대기 | plan §7 |
| 13 | Host VMM/bounded registration | **미착수** — 리스크 높음, 별도 패치 | plan D |
| 14 | 단일 패스 Loader | **장기 부채** — 재검토 트리거 4건 유지, 현행 결함 없음 | plan §8 |
| 15 | prefill::cpu_take / ExpertTier CPU 오버랩 | **보류(제외 유력)** — hy4flash 전용/qwen4exp 미사용 판단, 호출 체인 확인 남음 | plan C9/C10 |
| 16 | Upstream 추가 최적화 발굴 | **진행 중** — 1차 `8ba264c0..34f4c3bb` 192개 선별(7 후보), 2차 `34f4c3bb..8667cc8a` 4개(`bfe266fd` QSA만 후보). 포팅 완료: prefetch `6f1615ac`(벤치 검증 통과). 제외 확정: `948bebcf`/`31092eb9`. 미착수: `8d49d278`/`43b621ff`/`a950f834`/`bfe266fd` | plan §0 추적 2차 |
| 17 | exact_slots (비성능) | **미착수** — P0 강등 후 Phase 대기 | plan §1 |
| 18 | logprobs (비성능) | **미착수** | — |
| 19 | Windows crash handler (비성능) | **미착수** | — |

## 목록 밖으로 확정된 오늘 최대 성과

`kv-resident: 0` + `vram-elastic: false` 프로덕션 config — iq4 디코드 93→140~148 복원(+50%), iq3 agent +7.9%. 코드 변경 없음, config만.

## 공통 원칙 (GPT 답 원문)

서버 유휴 시간 측정, 독립 패치, sm_89/sm_86 한정, `src/platform/` 심 유지, parity test + `--quality` 게이트 통과 + 실측 개선 없으면 채택 없음.
