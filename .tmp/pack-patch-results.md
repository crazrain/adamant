# BRIDGE-REQ: patch-results-next-priorities

## 1. 패치 실장 결과 보고 (2026-11-21/22, Windows 실측)

적용 대상: adamant HEAD 위에 작성한 두 패치 (`mydocs/patches/unbuffered-reads.patch` 3파일 197줄, `mydocs/patches/plan-reserve.patch` 4파일). 서빙 엔진은 `D:\study\ai\adamant-exp\bin\Release\basalt.exe` (합산판, 원본 `basalt.exe.org` 백업).

### unbuffered reads
- Windows body 신설: `CreateFileW`/`ReOpenFile` + `FILE_FLAG_NO_BUFFERING|FILE_FLAG_OVERLAPPED`, `direct_fds` 추적, 읽기마다 이벤트+절대오프셋 overlapped pread. 상류 77ec04e5(#296)를 adamant file.cpp 구조에 어댑션.
- Linux body는 HEAD에 이미 존재(`O_DIRECT`, `/proc/self/fd/` 재열기) — 패치는 Windows 쪽 빈칸만 채움. 호출부(model_file/ram_load/direct_upload/mmproj)는 플랫폼 무관.
- 효과: 읽기 2.30→4.91 GB/s (100% unbuf), 일반 로딩 35→25s (−29%). `test_unbuffered_descriptor()`(8 동시 리더·short final sector·정렬 거부) 통과.

### plan_reserve
- `plan_reserve(reserve) = reserve + kPostPlanHostBytes` — RAM 티어 계획을 reserve+2GiB 기준으로. serving RAM 가드는 원래 reserve 그대로.
- 스트레스 실측(`--ram-reserve-mib 16384 --resident-budget-gib 70`): 70GiB 예산→가용치 클램프 발동, 워킹셋 40.9→35.6 GB, 가용 RAM 31.3→36.9 GB 유지, `RAM low` 가드 미발화(의도 동작).

### 벤치 (공식 방법론 준수: temp0/top_p1/seed1/추론 off/512캡/nonce/reused=0/서버 /metrics 판정/3회 중앙값)

| 항목 | IQ4_XS (min–max) | IQ3_XXS (min–max) | Δ |
|---|---|---|---|
| prefill 4k (4,008t) | 2,449 t/s (2,429–2,456) | 2,913 t/s (2,523–2,920) | +19% |
| prefill 16k (15,843t) | 3,536 t/s (3,350–3,582) | 3,673 t/s (3,346–3,742) | +3.9% |
| prefill 32k (34,110t) | 3,577 t/s (3,565–3,640) | 3,736 t/s (3,727–3,775) | +4.4% |
| chat decode (39t→512t) | 139.4 t/s (135.3–146.9) | 177.6 t/s (159.0–179.4) | +27% |
| agent decode (34,105t→512t) | 146.7 t/s (140.5–147.4) | 172.1 t/s (171.6–172.6, 유효 2런) | +17% |

### 판독 요약
- 벤치 구간 디스크 읽기 없음(모델 RAM 전체 상주, hit_rate 0.85–0.94, agent decode ≥ chat decode) → 이번 수치는 unbuffered와 무관, plan_reserve도 미클램프 조건이라 무영향. 두 퀀트 모두 같은 패치 바이너리라 Δ 비교는 신뢰 가능.
- unbuffered의 런타임 이득은 모델이 RAM에 안 들어가는 구성(미스가 디스크로 떨어질 때)에만 발동.
- IQ3_XXS가 전 항목 우세, decode +17~27% (대역폭 바운드에서 퀀트 축소 반영).

## 2. 요청

위 결과를 반영해서 **다음 우선순위 목록**을 뽑아줘. 조건:
- 각 항목: 목표 / 예상 이득(정량 가능하면 수치) / 비용·리스크 / 검증 방법(프로젝트 규칙: parity test, --quality 게이트, 프로파일).
- 프로젝트 범위 준수: CUDA sm_89/sm_86만, Blackwell 전용 경로 없음, 플랫폼 심(src/platform/) 유지, Linux/Windows 양쪽.
- 남은 후보 예시(이전 포팅 계획에서): gu2.cuh 실험, kDecMaxT 실험, 그 외 상류 커밋 포팅, MTP 경로, 원본 대비 A/B(basalt.exe.org) 등 — 우선순위는 네가 판단.
- 벤치로 이미 확인된 것(성능-목표 포팅은 실측 개선 없으면 채택 안 함)은 전제할 것.
- 답하지 말고 이 목록만: 순위대로 번호 매긴 항목 목록.
