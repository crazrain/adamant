=== bubble 0 (4127) ===
기존 패치 원본 대비 A/B 검증 — 최우선

목표: basalt.exe.org와 패치 적용 바이너리의 성능 및 안정성 차이를 확정해요.
예상 이득: Unbuffered 읽기 2.30→4.91 GB/s(+113%), 일반 로딩 35→25초(-29%)가 동일 조건에서 재현되는지 확인해요. plan_reserve는 스트레스 테스트에서 워킹셋 40.9→35.6GB, 가용 RAM 31.3→36.9GB를 기록했어요.
비용·리스크: 낮음. 단, 두 바이너리의 Git SHA, 컴파일 옵션, 모델 및 캐시 상태를 일치시켜야 해요.
검증: Cold/Warm 분리, 동일 양자화, 5회 반복, parity test, --quality 게이트. Windows와 Linux 양쪽에서 파일 읽기 정확성 및 플랫폼별 동작을 확인해요. unbuffered는 실제 디스크 미스가 발생하는 워크로드로 측정해요.

IQ3_XXS 품질 검증 및 기본 양자화 후보 선정

목표: 현재 측정된 가장 큰 성능 개선을 실제 운영 설정으로 채택할 수 있는지 판단해요.
예상 이득: IQ4_XS 대비 prefill +3.9~19%, chat decode +27%, agent decode +17%.
비용·리스크: 중간. 낮은 비트 양자화에 따른 한국어 생성 품질, 지시 이행, 장문 컨텍스트 정확성 저하 가능성이 있어요. 현재 성능 차이는 포팅 효과가 아니라 양자화 차이예요.
검증: 두 양자화의 동일 프롬프트 parity test, 프로젝트 --quality 게이트, 한국어·코드·장문 추론 평가. agent decode는 유효 2회뿐이므로 추가 측정해요. 품질 기준을 통과할 때만 기본 설정 변경을 고려해요.

gu2.cuh upstream +44줄 포팅 실험

목표: MoE IQ grouped gate/up 연산 최적화로 Qwen3.8 디코드 처리량을 높여요.
예상 이득: 정량 예측 불가. 해당 커널이 전체 디코드 시간에서 차지하는 비율에 따라 상한이 결정돼요. 커널 실행 시간과 호출 빈도를 먼저 측정해요.
비용·리스크: 중간. int2_at funnel-shift 변경의 경계 조건, 정렬, 수치 정확성 위험이 있어요. 실제 Qwen3.8 호출 경로 연결 여부부터 확정해야 해요.
검증: sm_89/sm_86 빌드, upstream 대비 parity test, --quality 게이트, Nsight Compute 커널 프로파일링, Qwen3.8 E2E decode tok/s 비교. Blackwell 전용 경로는 제외해요.

kDecMaxT 8→16 실험

목표: 디코드 단계의 처리량 및 커널 효율 개선.
예상 이득: 정량 근거 없음. 성공하면 decode tok/s 개선을 기대할 수 있지만, 2배의 설정값이 2배 성능을 의미하지는 않아요.
비용·리스크: 낮음~중간. 레지스터 사용량, occupancy, VRAM 증가, OOM 위험이 있어요.
검증: sm_89/sm_86 개별 빌드, parity test, --quality 게이트, Nsight Compute의 register/spill/occupancy 확인, VRAM peak 및 일반/speculative decode 각각 5회 측정.

MTP 경로 최적화 및 upstream 변경 조사

목표: Multi-Token Prediction 경로의 draft 생성과 검증 비용을 줄이고 실제 토큰 생성 효율을 높여요.
예상 이득: 미검증. MTP가 실제 활성화된 경우 speculative decode의 처리량 개선 가능성이 있어요.
비용·리스크: 중간~높음. draft와 target의 불일치, acceptance rate 하락, 추가 VRAM 사용 가능성이 있어요.
검증: 먼저 Adamant의 MTP 호출 경로와 upstream 변경을 비교해요. parity test, --quality 게이트, acceptance rate, accepted tokens/step, draft 비용, 최종 decode tok/s를 측정해요. 일반 decode와 분리해서 평가해요.

CPU offload 작업 분배 kTasksPerThreadAvx2

목표: AVX2 기반 CPU Expert 처리량과 GPU/CPU 청크 오버랩 개선.
예상 이득: upstream은 AVX512 사용 시 12, 미사용 시 8을 선택해요. Adamant의 12 고정 대비 AVX2 환경에서 개선 가능성이 있지만 수치는 미검증이에요.
비용·리스크: 낮음. 작업 분배 변경으로 thread utilization과 tail latency가 악화될 수 있어요.
검증: 동일 입력 parity test, --quality 게이트, CPU offload 전용 벤치, 스레드별 작업량과 CPU 사용률 프로파일. Windows/Linux 양쪽 컴파일 및 실행 확인.

budget_lend_room 메모리 예산 정책

목표: Expert와 complement/spares를 함께 고려해 RAM 예산 및 prompt lend/reclaim 동작을 안정화해요.
예상 이득: 직접적인 tok/s 개선은 미확인. 불필요한 reclaim 및 Expert reload 감소 가능성이 있어요.
비용·리스크: 중간. Resident 예산 계산과 lend/reclaim 순서 변경으로 기존 메모리 배치가 달라질 수 있어요.
검증: parity test, --quality 게이트, 동일한 resident workload에서 hit/reclaim/reload bytes, RAM peak, OOM 여부 프로파일링. Linux/Windows 공통 코어 코드로 구현하고 플랫폼별 메모리 동작을 확인해요.

exact_slots 캐시 용량 보장

목표: 명시적인 Expert Cache 설정이 조용히 축소되는 문제 방지.
예상 이득: 처리량 개선보다는 설정 예측 가능성과 오류 진단 개선이에요.
비용·리스크: 낮음. auto 설정까지 시작 거부하면 기존 사용자 호환성이 깨져요.
검증: auto 축소 허용, 명시 용량 확보 실패 시 거부, 요청 슬롯과 확보 슬롯 일치 여부를 테스트해요. parity test와 --quality 게이트를 통과하고 기존 기본 설정의 시작 동작도 확인해요.

spin_wait.hpp 디코드 대기 정책

목표: GPU 대기 스레드의 CPU 점유를 줄여 전체 시스템 자원 활용 개선.
예상 이득: CPU 사용률 감소 가능성. decode tok/s 개선은 미확인.
비용·리스크: 낮음~중간. 짧은 GPU 대기에서 yield가 오히려 디코드 지연을 증가시킬 수 있어요.
검증: parity test, --quality 게이트, 일반/speculative decode 분리 측정. tok/s, P95, context switch, CPU 사용률, GPU utilization을 프로파일링해요. 성능 회귀가 발생하면 채택하지 않아요.

DXGI pin budget 및 host VMM

목표: 실제 GPU 메모리 예산을 반영하고 Windows Host 등록 한도 문제를 완화해요.
예상 이득: 메모리 예산 산정 정확성 및 대규모 Resident Pin 안정성 개선. 직접적인 tok/s 개선은 미확인.
비용·리스크: DXGI 예산 조회는 중간, host VMM은 높음. iGPU와 RTX 4090의 LUID 혼동, WDDM 등록 실패, 메모리 매핑 오류가 주요 위험이에요.
검증: DXGI와 host VMM을 별도 패치로 진행해요. parity test, --quality 게이트, 실제 CUDA Device와 DXGI Adapter LUID 대조, pin 성공률, 실패 시 fallback 검증. Windows 전용 구현은 src/platform/ 심에 격리하고 Linux 구현과 기존 경로를 보존해요.

기타 Basalt upstream 커밋 선별 포팅

목표: 아직 조사하지 않은 sm_89/sm_86 호환 최적화와 기능 개선 후보 발굴.
예상 이득: 개별 변경에 따라 다르며 정량 예측 불가.
비용·리스크: 중간~높음. Blackwell 전용 코드, Qwen3.8 미연결 코드, Adamant 기존 최적화와 중복되는 코드를 잘못 가져올 위험이 있어요.
검증: 커밋 메시지가 아닌 실제 코드 diff와 Qwen3.8 호출 경로로 선별해요. CUDA 아키텍처 확인 → Windows/Linux 플랫폼 심 확인 → parity test → --quality 게이트 → Nsight 프로파일 → E2E 벤치 순서로 진행해요. 성능-목표 변경은 실측 개선이 없으면 채택하지 않아요.

=== bubble 1 (4995) ===
Windows unbuffered 최종 검증 및 커밋 — 상태: 재확인만 남음

목표: 대형 Expert pack 로딩에서 디스크 읽기 성능 향상과 RAM 경쟁 완화를 확정해요.
예상 이득: 이미 측정된 읽기 속도 2.30→4.91 GB/s(+113%), 일반 로딩 35→25초(-29%). 단, 디스크 미스가 발생하는 구성에서만 효과가 있어요.
비용·리스크: 낮음~중간. 일반 모드에서 관찰된 VRAM +246MiB, Working Set +3GB가 재현되는지 확인해야 해요.
검증: 대형 팩 Cold/Warm 로딩 시간 및 Peak RAM 공식 측정, 일반 모드 VRAM/WS 재측정, Windows 동시 읽기 테스트, Linux 기존 O_DIRECT 경로 회귀 확인. 기존 ctest 2건은 패치와 무관한 문제로 기록 유지.
완료 조건: 메모리 회귀가 허용 범위이고 기존 읽기 정확성이 유지되면 커밋해요.

plan_reserve 커밋 — 상태: 커밋만 남음

목표: RAM Expert 티어 계획 시 엔진 사후 사용분 2GiB를 확보해 메모리 압박을 완화해요.
예상 이득: 실측 Working Set 40.9→35.6GB(-5.3GB), 가용 RAM 31.3→36.9GB(+5.6GB). RAM low 가드 미발화.
비용·리스크: 낮음. RAM 티어가 축소되면서 Expert hit rate나 디코드 성능이 악화될 가능성은 관리해야 해요.
검증: 기존 빌드 및 스트레스 테스트 통과 결과를 근거로 커밋해요. Linux/Windows 공통 코드의 빌드 및 기존 테스트도 확인하고, Serving RAM 가드의 기존 reserve 동작을 보존해요.

IQ3_XXS 품질 검증 및 운영 양자화 선정 — 상태: 신규 검증

목표: 현재 확인된 가장 큰 디코드 성능 개선을 실제 운영에 채택할 수 있는지 판단해요.
예상 이득: IQ4_XS 대비 Prefill 4K +19%, 16K +3.9%, 32K +4.4%. Chat decode +27%, Agent decode +17%.
비용·리스크: 중간. 낮은 비트 양자화에 따른 한국어 표현, 장문 추론, 코드 생성 및 지시 이행 품질 저하 가능성이 있어요. Agent decode는 유효 측정이 2회뿐이에요.
검증: 동일 프롬프트와 파라미터로 parity test, 프로젝트 --quality 게이트, 한국어·코드·장문 추론 평가. Agent decode 추가 측정 및 5회 반복 중앙값 확보.
채택 조건: --quality를 통과하면서 실제 사용 품질이 허용 범위에 들어올 때 IQ3_XXS를 운영 양자화 후보로 승격해요. 엔진 포팅과는 별도 변경으로 관리해요.

exact_slots 캐시 용량 보장 — 상태: Phase 0 확인 후 Phase 2 진행

목표: 명시적인 Expert Cache 설정이 조용히 축소되는 문제를 방지해요.
예상 이득: 처리량 향상보다는 설정의 예측 가능성과 시작 오류 진단 개선이에요.
비용·리스크: 낮음. auto와 명시적 용량 지정의 의미를 잘못 구분하면 기존 사용자 설정이 깨질 수 있어요.
검증: Phase 0에서 CLI 의미 확인. auto는 축소 허용, 명시적 용량 보장 옵션은 확보 실패 시 시작 거부. 요청 슬롯과 실제 확보 슬롯 비교, parity test, --quality 게이트 및 시작/실패 테스트.
채택 조건: 기존 옵션 의미를 보존하면서 명시적 설정의 정확성을 보장할 때 진행해요.

MTP 경로 최적화 조사 및 실험 — 상태: 신규 유효 후보

목표: Draft 생성과 Target 검증 비용을 줄여 실제 speculative decode 처리량을 높여요.
예상 이득: 미검증. Acceptance rate와 Draft 비용에 따라 개선 폭이 달라져요. 현재 수치로 정량 예측할 수는 없어요.
비용·리스크: 중간~높음. Draft와 Target의 불일치, Acceptance rate 하락, 추가 VRAM 사용 가능성이 있어요.
검증: 먼저 Adamant의 실제 MTP 실행 경로와 Basalt upstream 변경을 비교해요. parity test, --quality 게이트, Draft tok/s, acceptance rate, accepted tokens/step, 최종 decode tok/s, VRAM을 측정해요. Nsight 프로파일로 Draft와 Verify 비용도 분리해요.
채택 조건: 단순히 Draft 속도가 빨라지는 것이 아니라 최종 생성 tok/s가 개선되어야 해요.
판정: 유효한 후보로 유지해요. 다만 upstream 변경의 Qwen3.8 연결이 확인되기 전까지 실제 포팅 작업으로 확정하지 않아요.

DXGI pin budget — 상태: 기존 Phase 3

목표: 현재 RAM 기반 휴리스틱을 실제 GPU 메모리 예산 기반으로 개선해요.
예상 이득: GPU 메모리 예산 산정 정확성과 Resident Pin 안정성 개선. 직접적인 tok/s 향상은 미검증이에요.
비용·리스크: 중간. iGPU와 RTX 4090의 LUID 혼동, DXGI 조회 실패, 기존 pin budget 회귀가 위험 요소예요.
검증: CUDA Device와 DXGI Adapter LUID 대조, NON_LOCAL 예산 조회, pin 성공률, 실패 시 fallback, parity test, --quality 게이트. src/platform/ 심을 유지하고 Linux 기존 구현을 보존해요.
채택 조건: 실제 4090의 예산을 정확히 반영하고 기존 환경에서 메모리 동작이 회귀하지 않아야 해요.

Windows 크래시 핸들러 — 상태: 기존 Phase 4

목표: Windows 엔진 비정상 종료 시 오류 종류, 주소, 현재 실행 위치 및 백트레이스를 기록해요.
예상 이득: 성능 향상은 없어요. 이후 포팅 과정에서 문제 원인을 추적하는 시간을 줄일 수 있어요.
비용·리스크: 낮음~중간. SEH, terminate handler, stack 처리 및 기존 오류 출력과의 충돌 가능성이 있어요.
검증: Windows 의도적 예외 및 terminate 테스트, 기존 오류 처리 회귀, Linux 플랫폼 구현 유지, parity test와 기존 테스트 통과.
채택 조건: 정상 실행 경로에 부작용 없이 크래시 진단 정보가 확보되어야 해요.

budget_lend_room — 상태: 기존 Phase 5

목표: Expert와 complement/spares를 함께 고려해 RAM 예산 및 Prompt Lend/Reclaim 동작을 개선해요.
예상 이득: 불필요한 reclaim 및 Expert reload 감소 가능성. 정량 이득은 미검증이에요.
비용·리스크: 중간. Resident 예산과 lend/reclaim 순서가 바뀌므로 기존 메모리 배치에 영향을 줄 수 있어요.
검증: 기존 코드와 upstream 함수 단위 diff, parity test, --quality 게이트, 동일 Resident workload에서 hit/reclaim/reload bytes, RAM peak, OOM 여부 및 tok/s 프로파일.
채택 조건: 실제 reclaim/reload 감소 또는 메모리 안정성 개선이 확인되어야 해요.

Host VMM 및 bounded registration — 상태: 기존 Phase 6

목표: Windows WDDM의 Host 메모리 등록 한계와 페이지 등록 중복 문제를 개선해요.
예상 이득: 대규모 Host Pin 안정성 향상. 직접적인 처리량 개선은 미검증이에요.
비용·리스크: 높음. VMM 매핑, NUMA 단위 분할, 페이지 수명 관리, 등록 실패 및 해제 경로에 영향을 줘요.
검증: DXGI 예산 기능과 별도 패치로 진행해요. parity test, --quality 게이트, --resident-pin 시작 및 종료, 반복 등록/해제, 등록 실패 fallback, Peak RAM과 GPU 메모리 프로파일을 확인해요. Windows 구현은 src/platform/ 심에 격리해요.
채택 조건: 기존 메모리 관리 동작을 보존하면서 등록 한계 회피 효과가 확인되어야 해요.

CPU/디코드 최적화 후보 — 상태: 기존 Phase 3 후속 검증

목표: GPU 대기 및 CPU Expert offload 효율을 개선해요.
예상 이득: CPU 사용률 감소, CPU offload 처리량 개선, 불필요한 스케줄링 비용 감소 가능성. 정량 근거는 아직 없어요.
대상 및 우선순위:
spin_wait: GPU 대기 중 CPU 점유 감소.
kTasksPerThreadAvx2: AVX2 환경의 작업 분배 최적화.
pool park 정책: 대기 및 스레드 양보 비용 개선.
tier_policy victim: Expert reload 및 eviction 감소.
비용·리스크: 낮음~중간. yield 도입에 따른 디코드 지연, CPU 작업 분배 불균형, 캐시 hit 증가에도 실제 tok/s가 개선되지 않는 문제가 있을 수 있어요.
검증: 각각 독립 패치로 parity test, --quality 게이트, CPU 사용률, context switch, P95 latency, 일반/speculative decode tok/s 측정. tier_policy는 동일 Expert 요청 trace 재생과 reload bytes를 추가 측정해요.
채택 조건: 실제 tok/s 또는 시스템 자원 효율의 개선이 확인된 항목만 승격해요.

Basalt upstream 추가 변경 조사 — 상태: 지속적인 후보 발굴

목표: 현재 분류되지 않은 sm_89/sm_86 호환 최적화 및 Qwen3.8 기능 개선 후보를 찾습니다.
예상 이득: 변경별로 상이하며 정량 예측 불가.
비용·리스크: 중간~높음. 기존 Adamant 최적화와 중복되거나 Qwen3.8 실행 경로에 연결되지 않는 코드, 아키텍처 의존성을 놓칠 위험이 있어요.
검증: merge-base 이후 커밋을 내용 중심으로 분석하고 호출 경로, 플랫폼 의존성, CUDA 아키텍처를 확인해요. 이후 parity test → --quality 게이트 → Nsight 프로파일 → E2E 벤치 순서로 진행해요.
채택 조건: sm_89/sm_86 호환성, Linux/Windows 동작, 실제 Qwen3.8 연결 및 측정 가능한 개선을 모두 충족해야 해요.