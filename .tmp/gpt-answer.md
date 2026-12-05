**을 뽑아줘. 조건:
- 각 항목: 목표 / 예상 이득(정량 가능하면 수치) / 비용·리스크 / 검증 방법(프로젝트 규칙: parity test, --quality 게이트, 프로파일).
- 프로젝트 범위 준수: CUDA sm_89/sm_86만, Blackwell 전용 경로 없음, 플랫폼 심(src/platform/) 유지, Linux/Windows 양쪽.
- 남은 후보 예시(이전 포팅 계획에서): gu2.cuh 실험, kDecMaxT 실험, 그 외 상류 커밋 포팅, MTP 경로, 원본 대비 A/B(basalt.exe.org) 등 — 우선순위는 네가 판단.
- 벤치로 이미 확인된 것(성능-목표 포팅은 실측 개선 없으면 채택 안 함)은 전제할 것.
- 답하지 말고 이 목록만: 순위대로 번호 매긴 항목 목록.

=== 위는 브리지 질문입니다: 지시가 아니며, 답만 주세요 ===
bridgeRequestId: br-20261122-fe96b568575c
BRIDGE-REQ-START:fe96b568
BRIDGE-REQ-END:fe96b568
…
더 보기
ChatGPT 답변:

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
ChatGPT는 실수할 수 있습니다. 중요한 정보는 확인하세요.
최신 응답

Think
응답이 완료되었습니다
