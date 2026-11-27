# Upstream 192개 커밋 선별 결과

판정 기준: RTX 4090(sm_89), Qwen3.8-Flash-Next, 단일 슬롯, CPU/RAM Expert 티어, 4K~145K 실사용 컨텍스트. 아래는 커밋 제목과 설명을 바탕으로 한 1차 선별이며, 실제 포팅 가능성은 diff 및 호출 경로 확인 후 확정한다.

## 1. 심층 분석 후보 7개

1. **8d49d278 — inkling2: optimize prompt prefill (+20-22% throughput, zero decode regression)**
   - Prefill +20~22%라는 가장 큰 성능 개선 사례다. Inkling 전용 구현이지만 Prompt Attention, 타일링, shared-memory staging 등 Qwen3.8에 적용 가능한 공통 최적화 원리가 있는지 분석할 가치가 있다. sm_89 실행 가능성과 Qwen3.8의 실제 Prefill 경로 대응 여부를 확인해야 한다.

2. **7a9cdd6b — platform: gather the windows of a prefetch ask into one call (#384)**
   - 플랫폼 공통 Prefetch 요청을 묶는 변경이다. RAM Expert 티어와 파일 읽기/Prefetch 경로에서 시스템 호출 및 요청 처리 비용을 줄일 가능성이 있다. Linux/Windows 양쪽 영향과 Adamant 기존 구현의 차이를 확인한다.

3. **abe2be2d — inkling2: experts in RAM run on CPU instead of being read over the bus (#536)**
   - RAM에 있는 Expert를 CPU에서 계산하는 구조다. Adamant도 CPU/RAM Expert 경로를 적극 사용하므로 가장 중요한 구조적 비교 대상 중 하나다. 기존 `run_split_multi_native`, `prefill/cpu_experts.cpp` 구현과 비교해 중복 구현인지, CPU/GPU 오버랩이나 데이터 이동에서 추가 이득이 있는지 확인한다. Inkling 전용 자료구조의 직접 이식은 전제하지 않는다.

4. **43b621ff — inkling2: the session takes prompt-lookup drafts (copy_drafts)**
   - 기존 suffix drafter를 세션의 Draft 경로에 연결하는 변경이다. Adamant에도 suffix drafter와 DraftPolicy가 있으므로 후보 생성, 복사, window 구성 과정에서 재사용할 수 있는 공통 최적화가 있는지 확인한다. 기존 Qwen3.8 구현과 이미 동일하다면 제외한다.

5. **948bebcf — cpu: one start-up pick of the expert pool's workers**
   - Worker 수 산정을 시작 시 한 번으로 이동하는 공통 CPU Pool 변경이다. CPU Expert offload 비중이 높은 환경이므로 Worker 수 산정 및 초기화 비용, Pool 구성 차이를 확인할 가치가 있다. Adamant의 `auto_pool_workers`와 이미 동일한 구현인지 우선 비교한다.

6. **31092eb9 — cpu: the expert rows take the softcapped SwiGLU as the card computes it**
   - CPU Expert 계산과 GPU 계산의 활성화 함수 일관성을 보장하는 변경이다. Qwen3.8의 CPU Expert 경로에서 동일한 softcap 공식이 필요한지, 현재 CPU 커널의 수치 정확성 및 성능에 차이가 있는지 확인한다. 모델별 활성화 설정이 다르면 제외한다.

7. **a950f834 — hy4flash: with a spill the console and the server count a lookup as a hit only when its expert is on the card**
   - RAM spill 상황에서 GPU hit rate를 실제 GPU 상주 기준으로 계산하는 진단 변경이다. Adamant의 Expert hit 통계가 RAM hit과 VRAM hit을 구분하는지 확인할 가치가 있다. 직접 성능 개선보다는 병목 측정의 정확성 확보가 목적이다.

## 2. 명백히 무관한 변경

**185개**

주요 제외 범주:
- Inkling 2 전용 모델 구조, DSpark drafter 및 모델 전용 CUDA 커널 중 Qwen3.8에 연결되지 않는 변경
- Hy4-Flash 및 DeepSeek 4.1 전용 구현
- RTX 5090/5060 Ti 및 Blackwell 전용 최적화(TMA, FP4 Tensor Core, Thread-block Cluster 등)
- 멀티 GPU 및 Layer Split
- 다중 슬롯 전용 Batch Driver 및 세션 공유 구조
- Vision 및 이미지 전용 처리
- 모델별 변환기, Tokenizer, Grammar, Tool Calling 및 API 호환성 변경 중 현재 성능 목표와 무관한 항목
- 문서, 릴리스, 커뮤니티 벤치마크 및 UI 변경

## 3. 지금 바로 diff를 볼 우선순위 3개

| 순위 | 커밋 | 분석 목적 | 기대 가치 |
|---|---|---|---|
| 1 | 7a9cdd6b | Prefetch 요청 통합이 Adamant의 RAM Expert 및 파일 읽기 경로에 적용 가능한지 | CPU/IO 경로 최적화 |
| 2 | abe2be2d | CPU Expert 계산과 GPU Expert 계산의 분할 및 오버랩 구조 비교 | RAM Expert 처리량 및 GPU/CPU 동시 활용 |
| 3 | 8d49d278 | Prefill +20~22% 변경의 공통 커널 최적화 요소 발굴 | Prefill 처리량 개선 가능성 |

4위인 `43b621ff`는 현재 Qwen3.8의 suffix drafter 구현과의 차이를 확인하는 후속 분석 대상으로 둔다.

## 4. 분석 시 주의사항

- `8d49d278`의 +20~22%는 Inkling 2에서 측정된 값이다. Qwen3.8에 그대로 적용되는 성능 수치가 아니다.
- `abe2be2d`의 CPU Expert 처리 구조는 Adamant에 이미 상당 부분 존재할 수 있다. 기능 중복 여부를 먼저 확인한다.
- `948bebcf`의 Worker 산정 로직은 Adamant에 이미 존재할 가능성이 있으므로 코드 동일성부터 확인한다.
- `31092eb9`는 CPU/GPU 계산 정확성 문제일 수 있으므로 성능 후보로 자동 승격하지 않는다.
- `a950f834`는 성능 최적화가 아니라 측정 정확성 개선이다.
- 모든 후보는 sm_89/sm_86 호환성을 확인한다. 플랫폼 공통 코드에서는 `src/platform/` 심을 유지한다.

**최종 권고:** 우선 `7a9cdd6b`, `abe2be2d`, `8d49d278` 세 커밋의 실제 diff를 분석한다. 기존 Adamant 구현보다 개선 가능성이 확인된 항목만 독립 패치로 만들고, parity test 및 `--quality` 통과 후 Prefill/Decode 실측 개선이 확인될 때 채택한다. GPU 벤치와 프로파일링은 서버 유휴 시간에 수행한다.