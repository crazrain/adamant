[BRIDGE-REQ:triage-20261123-a1] adamant 이식 트리아지 리뷰 — 우선순위/누락/리스크

## 우리 상황 (실측 기반)

- adamant = 업스트림 basalt의 포크. 베이스 실측 확인: 업스트림 v0.3.2 포함, v0.3.3 미포함.
  업스트림은 현재 v0.5.6. 우리 모델은 Qwen3.8-Flash-Next (MoE) 단일.
- 하드웨어: RTX 4090 Ada(sm_89) **전력제한 202.5 W** (모든 측정의 고정 조건), 시스템 RAM에
  전문가 대부분 + CPU 티어(AVX2)로 미스 서빙. 팩 IQ3_XXS, KV int8, kv-resident 0,
  spec decode 4, conversation cache 8슬롯. 프로파일 기반 어댑티브 티어(런당 ~2,650 스왑).
- 오늘 실측 기준선(202.5 W, 서버 벤치 3회 중앙값): prefill 4k 2,998 / 16k 3,701 / 32k 3,662 t/s,
  chat decode 167.1, agent decode(34k 프롬프트) 168.0 tok/s (리버트 후 정상 상태).

## 방금 겪은 사건 (이식 규칙의 근거)

업스트림 7a9cdd6b "platform: gather the windows of a prefetch ask into one call"을
"수치 중립(prefetch 힌트 전용)" 확인만으로 이식·배포 → 서버 디코드 -15~17% 회귀.
원인: PrefetchVirtualMemory는 범위 레지던트까지 대기하는 동기 호출. 옛 코드는 128 KiB씩
순차 호출인데 Windows 캐시매니저 순차 read-ahead가 이미 파이프라인화하고 있었음.
배치는 "대기 단위만 64 MiB로 키우고 병렬 이득은 없는" Windows 조건부 회귀였음.
리버트 후 전량 회복(142.5/146.2 → 167.1/168.0). 업스트림은 Linux 본문이 사실상 no-op이라
그들 환경에서 드러나지 않았고, 최신 v0.5.6까지 그대로임.
→ 새 규칙: **항목별 단독 cherry-pick → 실서버 스왑 + 디코드 레이트 A/B 통과 후 머지.**

## 트리아지 결과 (0.3.2..0.5.6, 819커밋 → 후보 365 → adamant 기존재분 제외)

Tier A — 디코드/프리필 직결 (우선순위 순으로 제안):
- A1 25420d2d kernels: IQ3_S/IQ3_XXS/IQ2_S CPU rows gather their grid rows where gathers are fast (#281)
- A2 0d6ce1e3 cpu: longer native multi-token row tasks on AVX2 (#255)
- A3 6370f0ba decode: the draft wait, JobRunner::join and the adapt go-spin yield their core after 50 us (#246)
- A4 97bf1f16 + d7558e4e spec: suffix drafter 8-gram 인덱스 + reset이 채운 슬롯만 클리어
- A5 073937e5 + e7bd2d1a + d7e3341f spec: drafter chance 기반 창 선택 + 창 크기별 라운드 비용 스케일 + 사전 수용 판정 (우리가 이미 이식한 결정화 408e8373의 후속)
- A6 a728f193 qwen4exp: prompt read chunk별 다음 chunk n-gram 행 병행 워밍
- A7 bfe266fd prefill: parallelize wide QSA threshold selection
- A8 ec341726 kernels: the staged Q6_K kernel reads a warp's rows before their dots
- A9 62a77f53 + 5d129446 core: expert tier give-away by per-expert lookup counts + PROBE adapt: displaced expert only in a fitting free slot (#330)

Tier B — 견고성: 3ac46aad(RAM 예산 free places #366), 7bdb81ce(lend region #329),
4039751f(stdin reader), edd09ff3(ngram failed open)

Tier C — 대형: batch rounds(동시 요청 처리량, 현재 1슬롯이라 후순위), loader 일원화,
Windows host VMM #297(중위험)

채용불가: FP4/FP8 prefill 제품군·TMA·MXFP8·NVFP4(Blackwell 전용), inkling2/hy4/deepseek(타 모델),
cgroup(Linux), 7a9cdd6b(리버트済み)

## 질문 (항목별로 답해주세요)

1. **우선순위 비판**: A1~A9 순서가 우리 병목(CPU 티어 디코드, 202.5 W)에 맞나? 기대효과 순으로
   다시 정렬한다면? 특히 A5(chance 기반 창 선택)를 지금 결정화가 잘 작동 중인데 건드려야 하나.
2. **누락**: 위 필터(모델고유/Blackwell/문서 제외)로 잘렸을 수 있는, Qwen MoE + CPU 티어 +
   Windows 디코드 경로에 영향 줄 만한 0.4.0~0.5.6 변경이 떠오르나? (예: serve 레이트 정책,
   conversation cache, 어댑티브 티어 정책 변경 등)
3. **리스크**: A7(QSA threshold — sm_89 호환 미확인), A9(티어 give-away — 우리 어댑티브 티어와
   충돌 가능), Tier C의 Windows host VMM #297 — 각각 우리가 특히 주의할 지점.
4. **게이트 설계**: 항목별 cherry-pick → 스왑 벤치(3회 중앙값, chat/agent decode)에서
   "통과" 기준을 어떻게 잡는 게 좋나? (예: 에이전트 디코드 -1% 이내 + 프리필 -2% 이내,
   런 간 분산 고려) 6f1615ac 같은 조건부 회귀(오프라인 무영향/서버 발현)를 놓치지 않을 최소 측정.
