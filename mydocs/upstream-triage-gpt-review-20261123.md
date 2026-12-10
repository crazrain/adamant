# 업스트림 트리아지 GPT 리뷰 원문 (2026-11-23, 브리지 라운드 br-20261123-e76375403c41)

원본: `~/.chatgpt-bridge/projects/p-2a492908fc76/transcripts/triage-review.md`.
판정·채택/기각 결정은 `upstream-triage-20261123.md`가 진실이고, 이 파일은 근거 원문 보존용이다.
실측 검증으로 정정된 점: A1의 AVX-VNNI 우려는 우리 머신(Ultra 7 265K + 빌드 VNNI 정의) 충족으로 해소.

---

총평

트리아지의 방향은 대체로 맞지만, 현재 제시된 순위는 CPU Expert 티어 병목과 Windows 서버 실행 경로를 충분히 반영하지 못해요.

제가 다시 정렬한다면 다음과 같습니다.

A2 — AVX2 CPU Expert 작업 분할
A3 — Decode 및 adapt 대기 스레드의 spin/yield
A1 — IQ3_XXS CPU row gather. 단, ISA 조건 확인 필요
A9 중 5d129446 — 가변 크기 Expert 슬롯의 안전성 수정
A9 중 62a77f53 — 사용 빈도 기반 VRAM 슬롯 교체 정책
A4 — suffix drafter의 8-gram 인덱스
누락 후보 948bebcf — CPU worker 수 결정 로직

다만 이 순위는 아직 성능 측정 우선순위이지, 포팅 승인 순위는 아니에요. 7a9cdd6b에서 얻은 교훈을 적용하면 모든 후보를 단독 포팅하고 Windows 실서버에서 확인해야 해요.

1. A1~A9 우선순위 비판
A2를 1순위로 올리는 이유

0d6ce1e3은 AVX2 native multi-token Expert 경로에서 스레드당 row task 수를 12개에서 8개로 줄여요.

이유는 AVX2가 AVX-512보다 한 번에 처리하는 데이터가 적어 기존 12개 task가 길게 남기 때문이에요. 작업을 8개로 줄이면 짧은 CPU Expert 작업에서 claim과 activation overhead를 줄일 수 있다는 판단이에요. 변경 규모도 4줄에 불과해요. 
GitHub

현재 워크로드와 직접 연결되는 후보예요.

IQ3_XXS Expert를 CPU에서 처리해요.
CPU 티어가 GPU Expert 경로와 병렬로 동작해요.
AVX2 환경이에요.
decode 중 CPU 작업의 완료 시점이 GPU 다음 window 진행에 영향을 줄 수 있어요.

특히 이 변경은 복잡한 알고리즘 교체가 아니라 task granularity 조정이어서 첫 번째 실험 대상으로 적절합니다.

A3을 2순위로 올리는 이유

6370f0ba는 세 군데의 대기 루프를 수정해요.

Decode thread의 draft wait
JobRunner::join()
Adaptive tier의 go-spin wait

기존에는 일정 횟수 동안 CPU relax로 대기하다가 뒤늦게 yield했어요. 변경 후에는 50us 이후 코어를 양보하는 SpinWait를 사용합니다. 커밋 설명 자체가 스케줄러 지연으로 GPU가 다음 window를 시작하지 못하는 현상을 문제로 들고 있어요. 
GitHub

이 변경은 현재 환경에서 주목할 가치가 있어요.

CPU Expert 작업과 adaptive tier가 함께 돌아가는 동안, 대기 스레드가 CPU 코어를 계속 점유하면 실제 일을 수행하는 worker의 실행이나 다음 adapt 단계의 진행이 늦어질 수 있기 때문이에요.

다만 반대 방향의 위험도 있어요. 짧은 작업이 끝났을 때 이전보다 scheduler wake-up 비용이 커질 수 있습니다. 따라서 무조건 빨라진다고 볼 수는 없어요.

A2와 A3은 서로 다른 원인을 다루므로 각각 독립적으로 측정해야 합니다.

A1은 조건부 3순위

25420d2d는 IQ3_S, IQ3_XXS, IQ2_S CPU row를 처리할 때 grid row를 gather하는 경로를 추가해요. 단순히 모든 CPU에서 켜지는 변경이 아니라 AVX-VNNI 빌드에서 gather가 빠른 코어에 적용하는 최적화예요. 혼합형 CPU의 효율 코어에는 기존 half-at-a-time 방식을 유지한다고 설명합니다. 출력 비트는 동일하다고 명시되어 있어요. 
GitHub

IQ3_XXS를 기본 팩으로 쓰는 현재 환경에는 대상 데이터 형식이 일치합니다.

다만 현재 CPU 빌드가 실제로 이 경로를 사용할 수 있는지부터 확인해야 해요. Intel의 265K 공개 제품 사양에는 AVX2가 명시되어 있지만 AVX-VNNI는 별도로 기재되어 있지 않아요. 따라서 AVX2 지원만으로 A1이 적용된다고 판단하면 안 됩니다. 실제 CPUID와 빌드의 ISA dispatch를 확인해야 해요. 
Intel

A1은 적용 가능하면 기대할 가치가 있지만, 지금 바로 포팅할 후보는 아니에요.

A5는 현재 Qwen3.8 MTP에 바로 적용할 후보가 아니에요

여기서는 기존 트리아지에서 중요한 구분이 빠졌다고 봐요.

073937e5의 핵심은 각 draft가 제공하는 confidence를 이용해 최적 verify window를 선택하는 방식이에요. 각 confidence 구간의 실제 수용률을 학습하고, 예상 committed tokens/ms가 가장 높은 window를 선택합니다. 
GitHub

그런데 이 기능은 drafter가 각 draft의 확률을 제공한다는 전제에 의존해요.

후속 d7e3341f의 call-site 변경 목록에는 dense, DeepSeek41, Hy4 경로가 있지만 src/models/qwen4exp는 나타나지 않아요. 따라서 이 기능이 Qwen3.8-Flash-Next의 현재 MTP 경로에 그대로 적용되는지는 별도 확인이 필요합니다. 
GitHub

그리고 현재 Adamant에는 deterministic DraftPolicy가 이미 포팅되어 있고, 실측상 adaptive window가 잘 작동하고 있죠.

제 권고는 다음과 같아요.

073937e5: Qwen MTP가 per-draft confidence를 제공하고 이 API를 호출하는지 확인 전까지 보류
e7bd2d1a: 공통 round-cost 추정 로직 변경이 Qwen 경로에 실제 영향을 주는지 확인
d7e3341f: Qwen call-site가 없는 상태라면 우선순위에서 제외

즉, A5 세 커밋을 하나의 묶음으로 이식하지 않는 게 맞아요.

A4는 반복 프롬프트가 많은 경우에만 가치가 있어요

97bf1f16은 기존 trigram 인덱스에서 최신 반복 4개만 보관하던 한계를 보완해요. 8-gram 인덱스를 추가해 오래된 반복 소스도 찾고, 두 인덱스 중 긴 match를 사용합니다.

업스트림은 Qwen3.8-27B의 33K context 파일 편집 작업에서 window당 draft 수와 decode 속도 개선을 보고했어요. 반면 1~3K 컨텍스트는 노이즈 범위였다고 밝혔습니다. 
GitHub

현재 사용자 환경에 대입하면:

반복되는 코드나 과거 프롬프트의 인용이 많은 Agent 세션이라면 유리할 수 있어요.
일반 대화나 반복 구간이 없는 요청에는 이점이 제한적이에요.
Qwen3.8-Flash-Next에서 같은 개선이 나타난다는 실측은 아직 없어요.

A4는 실제 suffix draft hit 비율과 accepted tokens/window를 확인한 다음 진행하면 됩니다.

A7은 여전히 낮은 우선순위예요

앞서 분석한 QSA wide threshold selection 최적화입니다.

실제 발동 조건은 컨텍스트 길이만으로 결정되지 않고 다음 세 조건을 모두 만족해야 해요.

일반 텍스트
max_blocks > 33,792
nq > 16
active_blocks >= 4,608

따라서 4K, 16K, 32K prefill과 34K agent decode에는 기대 효과가 없어요. 135K 이상 장문 prefill에서도 실제 dispatch가 일어나는지 확인해야 합니다.

sm_89는 warp shuffle과 ballot 같은 표준 CUDA 기능을 지원하므로 아키텍처 차원의 장벽은 낮아요. 다만 실제 빌드와 parity는 sm_89 환경에서 확인해야 하고, register 사용량과 occupancy도 비교해야 합니다.

결론적으로 A7은 장문 prefill 전용 최적화 후보로 남기는 게 맞아요.

A9는 두 커밋을 분리해서 봐야 합니다

이 부분은 현재 트리아지에서 가장 중요한 수정 사항 중 하나예요.

5d129446: PROBE adapt의 슬롯 크기 안전성

레이어별 Expert blob 크기가 다른 팩에서 PROBE adapt가 이동된 Expert를 크기가 맞지 않는 빈 슬롯에 넣을 수 있는 문제를 수정해요. 잘못된 슬롯에 복사하면 다음 슬롯을 침범하거나 arena 끝을 벗어날 수 있는 문제가 있었어요. 수정 후에는 blob이 들어갈 수 있는 free slot만 선택합니다. 
GitHub

IQ3_XXS user-defined mixed quantization 팩이 레이어별로 서로 다른 Expert blob 크기를 가지는지 확인해야 해요. 실제로 크기가 다르고 PROBE adapt가 해당 경로를 사용한다면 이 수정은 성능 후보가 아니라 안전성 후보예요.

62a77f53: Expert 사용 빈도 기반 victim 선택

이 커밋은 VRAM slot 교체 시 LRU만 쓰지 않고 Expert lookup 횟수를 반영하는 정책을 추가해요. 자주 재사용되는 Expert의 슬롯을 유지하고, 드물게 사용되는 Expert를 먼저 내보냅니다. 다만 victim_half_life 기본값 0은 기존 LRU 동작을 유지해요. 
GitHub

현재 Adamant의 profile 기반 adaptive tier와는 별개의 정책으로 봐야 해요.

Adamant의 profile은 어떤 Expert를 VRAM에 둘 것인지와 이동 순서를 결정해요.
이 기능은 이미 VRAM에 있는 Expert 중 어느 슬롯을 내줄지에 영향을 줘요.

따라서 단순히 cherry-pick한다고 즉시 성능이 좋아지는 것은 아니고, 실제로 victim_half_life를 설정하고 forget_use()를 올바른 요청 경계에서 호출해야 의미가 있어요.

2. 누락 후보

제가 확인한 업스트림 변경 중 현재 환경과 연결되는 후보는 다음과 같아요.

① 948bebcf — CPU worker 수 결정 로직

CPU Expert 티어가 있는 환경이라면 놓치면 안 되는 후보예요.

이 커밋은 worker 수 결정을 ExpertTier 내부에서 분리하고, 시작 시점에 머신의 CPU topology와 affinity를 고려해 worker 수를 결정하도록 변경해요. 명시적으로 --pool-workers를 설정했다면 그 값을 우선 사용합니다. 
GitHub

현재 265K처럼 P-core와 E-core가 공존하는 CPU에서는 worker 수와 affinity가 decode 성능에 영향을 줄 수 있어요.

다만 이 커밋이 worker 수를 실제 벤치마크로 자동 탐색해 최적화하는 기능은 아니에요. 머신 topology 기반으로 기본값을 결정하는 기능입니다.

우선 확인할 사항은 Adamant의 현재 worker 수가 자동인지 명시값인지, 그리고 실제 worker affinity가 P/E-core에 어떻게 배치되는지예요.

이미 13개 worker와 적절한 affinity를 사용한다면 이 커밋으로 얻을 이득은 작을 수 있어요.

② 12e527e — Windows CUDA host registration / Host VMM

이 후보는 Windows 환경이므로 검토할 가치가 있어요.

업스트림은 대형 Expert RAM 영역을 단일 host registration에 의존하지 않도록 Host VMM으로 구성하는 경로를 추가했어요. 최대 2GiB 단위의 물리 backing으로 연속 가상 주소를 구성하고, 기존 portable registration을 fallback으로 유지합니다. Windows에서 55.71GiB의 Qwen Expert RAM을 CUDA-pinned 상태로 만든 검증도 공개되어 있어요. 
GitHub

다만 이 변경은 단순한 메모리 안정성 패치로만 취급하면 안 돼요.

업스트림도 더 넓은 pin coverage가 기존 CPU/PCIe 라우팅을 바꿀 수 있다고 명시하고 있습니다. 따라서 현재 CPU tier에서 처리하던 Expert 중 일부가 GPU에서 직접 접근하는 형태로 바뀌거나, 복사 경로와 접근 패턴이 달라질 가능성을 확인해야 해요.

현재 IQ3_XXS의 40.4GiB RAM이 이미 정상적으로 page-locked 되고 있으므로, 지금 당장 반드시 필요한 수정이라고 보기는 어려워요.

제 판단은 안정성·메모리 관리 후보로 보류하되, 적용한다면 Windows 실서버 디코드 A/B를 필수로 하는 것입니다.

③ 3ac46aad — RAM 예산과 adaptive swap free slots

이것은 기존 Tier B에서 더 높은 우선순위로 올릴 만해요.

문제는 resident budget이 Expert complement만 겨우 담고 adaptive swap에 필요한 free places를 담지 못하는 경우였어요. 업스트림 사례에서는 RAM 예산 38GiB, complement 37.79GiB, free places 749MiB일 때 swap이 exchange buffer 경로로 밀리면서 decode가 154에서 72 tok/s로 떨어졌어요. GPU Expert cache hit rate도 78%에서 20~51%로 하락했습니다. 수정은 complement와 free places를 모두 수용할 수 있을 때만 prompt lend region을 유지합니다. 
GitHub

현재 2,650회 안팎의 swap이 발생하는 환경에서는 free place 부족이 직접적인 성능 리스크가 될 수 있어요.

다만 96GiB RAM을 사용하고 있고 실제 resident budget에 여유가 충분하다면 이 문제가 재현되지 않을 수 있습니다.

확인할 것은 다음 세 가지예요.

RAM budget이 Expert complement를 얼마나 초과하는지
adaptive swap에 필요한 free place가 실제로 확보되는지
exchange buffer 경로가 사용되는지

이 세 가지가 문제가 없다면 포팅 우선순위는 내려도 됩니다.

④ 7bdb81ce — prompt lend region 유지

이 커밋은 RAM budget이 Expert complement 전체를 수용할 때 prompt 경로의 lend region을 유지하도록 해요. 기존에는 전체 Expert complement를 RAM에 담을 수 있어도 prompt 경로가 lend region을 끄면서 긴 prompt가 256-token 단위로 반복해서 Expert를 읽는 문제가 있었습니다. 
GitHub

다만 이 문제는 주로 prompt read와 decode slot이 동시에 동작하는 경로에서 의미가 있어요. 현재 단일 슬롯 사용 환경에서는 우선순위가 낮습니다.

⑤ v0.5.6의 공통 batch driver

이것도 후보 목록에서 주의할 부분이에요.

v0.5.6에서는 Qwen3.8-Flash-Next를 포함한 모든 모델이 공통 batch driver를 사용하도록 바뀌었어요. 업스트림은 Qwen3.8-Flash-Next의 단독 요청에서 출력과 decode가 기존 릴리스 대비 1% 이내라고 보고했지만, 이는 RTX 5090 400W 조건의 검증이에요. 현재 4090 202.5W + CPU Expert 티어의 결과를 보장하지는 않아요. 
GitHub

단일 슬롯이므로 병렬 요청 처리량 개선 자체는 현재 우선순위가 낮아요. 하지만 공통 batch driver 도입은 단일 요청 경로에도 코드 구조 변화를 가져오므로 전체 이식 시 반드시 별도 회귀 게이트를 통과해야 해요.

Conversation cache와 serve rate 정책

Conversation cache는 별도의 검증 항목으로 남기는 게 좋아요.

업스트림의 prompt checkpoint와 parked conversation cache는 prompt 재사용, restore 시간, RAM 사용량에 영향을 줄 수 있어요. 하지만 요청이 이미 decode에 들어간 뒤의 CPU Expert 계산량을 직접 줄이는 성격은 아닙니다. 
GitHub
+1

따라서 현재 8슬롯 cache가 켜져 있다면 다음 두 결과를 별도로 측정해야 해요.

캐시가 없는 신규 prompt
기존 conversation을 복원하거나 이어가는 요청

두 조건을 섞으면 prefill과 TTFT 비교가 왜곡될 수 있어요.

Serve 경로에서는 A3의 SpinWait 변경이 현재 decode 진행에 더 직접적인 후보예요. 여기에 batch driver 변경을 별도의 통합 회귀 대상으로 두면 충분합니다. 현재 확인한 자료만으로 별도의 serve rate 정책 변경이 1-slot decode를 개선한다고 단정할 근거는 부족해요.

3. A7, A9, Windows Host VMM 위험 평가
후보	주요 위험	현재 환경의 판단
A7 QSA threshold	Warp 동기화, mask, register 증가, occupancy	sm_89 컴파일·parity 확인 필요. 적용 빈도 낮음
A9 62a77f53	LRU와 사용 빈도 정책의 충돌, 장기적인 cache retention	기존 adaptive profile과 분리 측정
A9 5d129446	잘못된 크기의 Expert를 슬롯에 배치할 가능성	mixed quant 팩의 blob 크기가 다르면 안전성 우선
12e527e Host VMM	Windows VMM mapping, registration fallback, alias 수명, CPU/PCIe 경로 변화	1-GPU Windows 조건에서 독립 검증
3ac46aad	free place 부족으로 swap이 느린 경로로 전환	budget 경계에 있을 때 우선 검증

특히 A9는 두 기능을 합쳐서 평가하지 않는 게 중요해요.

5d129446은 잘못된 슬롯에 Expert를 복사하는 안전성 문제를 막는 변경이고, 62a77f53은 cache victim을 선택하는 정책 변경이에요. 서로 다른 목적과 위험을 가지고 있습니다.

Host VMM도 별도 분리해야 해요. Windows에서 40GiB 넘는 RAM이 정상적으로 pinned 되더라도, GPU-visible alias와 host memory mapping이 달라지면 CPU/PCIe 경로의 비중이 달라질 수 있어요. 업스트림도 이 경로에서 Linux는 기존 동작을 유지하고 Windows single-GPU를 주요 대상으로 검증했습니다. 
GitHub

4. 실서버 회귀 게이트 설계

이번 사건을 기준으로 하면, 기존의 3회 중앙값만으로 통과시키는 것은 부족해요.

측정 순서

각 커밋은 다음과 같이 독립적으로 평가하는 게 좋아요.

1단계 — 빌드와 정확성

sm_89 빌드
관련 unit/parity test
greedy identity
기존 출력의 불필요한 변화 여부
메모리 경계 및 OOM 확인

2단계 — 기본 서버 벤치

모든 테스트는 현재 기준 조건인 RTX 4090 202.5W로 고정합니다.

항목	기준 입력	측정값
Chat decode	약 4K prompt, 512 output	서버 decode tok/s
Agent decode	약 34K prompt, 512 output	서버 decode tok/s
Prefill	4K	prefill tok/s
Prefill	16K	prefill tok/s
Prefill	32K	prefill tok/s

A7은 이 테스트로 충분하지 않아요. 실제 wide dispatch를 발생시키는 135K~145K 프롬프트를 추가해야 합니다.

A4는 반복 코드/반복 인용이 있는 프롬프트를 별도로 포함해야 하고, A9는 expert cache hit와 swap 수를 함께 봐야 합니다.

3단계 — Windows 서버 실사용 경로

오프라인 basalt-bench 결과만으로 통과시키지 않는 게 핵심이에요.

이번 7a9cdd6b 회귀처럼 Windows API 호출이 서버 decode에 영향을 줄 수 있기 때문이에요. 따라서 최종 판정은 반드시 Windows에서 basalt serve를 띄운 상태로 진행하고, /metrics와 서버 요청 레코드로 측정해야 해요.

통과 기준

저라면 다음 기준을 사용하겠습니다.

지표	허용 회귀	통과 기준
Chat decode	-1%	중앙값 기준 -1% 이내
Agent decode	-1%	중앙값 기준 -1% 이내
Prefill 4K	-2%	중앙값 기준 -2% 이내
Prefill 16K	-2%	중앙값 기준 -2% 이내
Prefill 32K	-2%	중앙값 기준 -2% 이내
OOM/크래시	0회	발생 시 즉시 탈락
Greedy identity	동일	예상하지 못한 출력 차이가 없어야 함

다만 이 기준을 3회 중앙값에만 적용하면 런 간 분산이 큰 경우 오판할 수 있어요.

분산을 포함하는 측정 방법

첫 번째 screening은 기존처럼 3회 중앙값으로 진행해도 괜찮아요. 하지만 통과 여부를 결정할 때는 A/B를 번갈아 실행하는 5개 이상의 paired sample을 권장해요.

예를 들어:

각 쌍에서 같은 prompt, 같은 profile, 같은 server 설정을 사용합니다. 매 run은 동일한 초기 profile에서 시작하도록 하고, adaptive profile이 저장되거나 바뀌는 상태도 통제해야 해요.

최종 판정은 다음 방식이 좋아요.

각 paired sample의 상대 변화율을 계산
그 변화율의 중앙값을 비교
baseline 반복 측정의 MAD로 노이즈 수준을 산출
95% bootstrap CI로 회귀가 노이즈인지 확인

성능 최적화 커밋으로 인정하려면 다음을 모두 만족하도록 하는 게 좋겠어요.

대상 지표 개선이 최소 2% 또는 baseline 노이즈의 2배 이상
Chat/Agent decode의 중앙값 회귀가 각각 1% 이내
Prefill 회귀가 각 항목 2% 이내
95% paired CI에서 허용 한계를 넘는 회귀가 확인되지 않을 것
OOM, 크래시, 출력 불일치가 없을 것

측정 결과가 허용 범위 안이지만 개선 폭이 노이즈보다 작다면, 해당 커밋은 성능 개선이 입증되지 않은 중립 패치로 기록하는 편이 맞아요.

각 후보별 추가 지표

성능 숫자만으로 원인을 찾기 어려우므로 후보에 따라 아래 지표도 확보하면 좋아요.

후보	함께 기록할 지표
A1, A2	CPU Expert 처리 시간, worker utilization, P/E-core load
A3	decode window 사이 GPU idle 시간, CPU scheduler 대기
A4	suffix match 길이, accepted drafts/window
A9	VRAM expert hit rate, swap count, victim 분포
Host VMM	page-lock 성공량, fallback 발생량, PCIe traffic
A7	wide dispatch 횟수, wide kernel 시간
worker 정책	worker count, affinity, CPU Expert 처리량

특히 A9는 단순히 decode tok/s만 비교하면 안 돼요. 정책이 VRAM Expert cache hit rate를 올리는 대신 특정 요청의 cold start를 악화시키는 상황도 있을 수 있기 때문이에요.

최종 추천 실행 순서

제가 지금 Adamant에서 진행한다면 이렇게 하겠습니다.

순서	대상	조치
1	5d129446	mixed quant blob 크기와 PROBE adapt 슬롯 크기 안전성 확인
2	0d6ce1e3	AVX2 native multi-token task 조정 단독 A/B
3	6370f0ba	SpinWait 단독 A/B
4	25420d2d	AVX-VNNI 지원 및 dispatch 확인 후 A/B
5	948bebcf	고정 worker 수와 자동 worker 설정 비교
6	62a77f53	opt-in victim policy를 별도 실험
7	97bf1f16	반복 프롬프트에서 suffix 효과 확인
8	12e527e	Windows Host VMM의 pin 및 PCIe 경로 검증
9	3ac46aad	resident budget/free places 경계 조건 확인
10	bfe266fd	135K+ wide dispatch가 충분할 때 재검토

A5는 현재 Qwen3.8 MTP 경로 적용이 확인되기 전까지 제외하고, A6는 single-slot + 현재 prompt 경로에서 실제로 다음 chunk PLE warming이 필요한지 확인한 후 판단하면 됩니다.

가장 먼저 할 일은 A2와 A3의 단독 A/B예요. 현재 실측 병목과 직접 연결되고, 변경 범위가 비교적 좁습니다. 그리고 A1은 CPU ISA 조건부터 확정하는 게 맞아요.

핵심은 이번부터 업스트림의 성능 주장이나 Linux 측정 결과를 Windows 4090 서버에 그대로 적용하지 않는 것입니다. 특히 이번 7a9cdd6b 사례처럼 오프라인 성능과 실서버 성능이 다를 수 있으므로, 실서버 스왑 벤치에서 통과하기 전에는 어떤 최적화도 기본 브랜치에 넣지 않는 것을 원칙으로 삼는 게 좋겠어요.
