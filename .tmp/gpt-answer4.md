=== bubble 0 (8650) ===
성능 개선 우선순위
1. IQ3_XXS 품질 검증 및 운영 양자화 선정
목표: 현재 확인된 가장 큰 디코드 성능 개선을 운영 환경에 적용해요.
기대 이득: IQ4_XS 대비 Prefill 4K +19%, 16K +3.9%, 32K +4.4%. Decode +17~27%.
근거 신뢰도: 실측. 단, Agent decode는 유효 측정 2회이므로 추가 측정 필요.
비용·리스크: 중간. 낮은 비트 양자화에 따른 한국어 생성, 장문 추론, 코드 생성 품질 저하 가능성이 있어요.
검증: 동일 프롬프트로 parity test, --quality 게이트, 한국어·코드·장문 추론 평가. 5회 반복 중앙값 확보.
채택 조건: 품질 게이트 통과 및 실사용 품질 유지. 통과하면 엔진 코드 변경 없이 즉시 성능 개선을 확보할 수 있어요.
2. Unbuffered Reads 최종 성능 검증
목표: 이미 적용한 Windows unbuffered 읽기의 대형 Expert pack 로딩 개선 효과를 확정해요.
기대 이득: 읽기 2.30→4.91 GB/s(+113%), 일반 로딩 35→25초(-29%).
근거 신뢰도: 실측. 대형 팩 Cold/Warm 환경에서 공식 측정은 아직 필요해요.
비용·리스크: 낮음. 일반 모드의 VRAM +246MiB, Working Set +3GB가 단일 표본에서 관찰됐어요.
검증: 원본 바이너리와 현재 커밋 바이너리 A/B, 대형 팩 Cold/Warm 각각 5회, Peak RAM, Commit, VRAM, 디스크 I/O 측정. 읽기 정확성 parity test.
실행 조건: 서버 유휴 시간.
3. MTP 성능 최적화
목표: 활성화된 Draft/Verify 경로의 토큰 수용률을 높이고 추론 비용을 줄여요.
현재 실측: drafts_offered=1125, accepted=802, 수용률 71.3%, forward pass당 약 3.1토큰.
기대 이득: 수용률 71→85% 개선 시 디코드 약 +13% 수준의 산술 추정치. 실제 tok/s 개선과는 차이가 있을 수 있어요.
근거 신뢰도: 현재 수용률은 실측, +13%는 산수 추정.
비용·리스크: 중간~높음. Drafter 품질, Draft 비용, 수용률, 추가 VRAM 사이의 균형이 중요해요.
선행 분석: Basalt upstream의 MTP 관련 변경은 아직 미분석이에요. 우선 conditional.cpp, Drafter, Tree Speculation, Window 크기 관련 upstream diff와 Adamant 구현을 비교해요.
검증: Draft tok/s, acceptance rate, accepted tokens/step, Draft/Verify 시간, 최종 decode tok/s, VRAM 프로파일. parity test, --quality 게이트.
우선 실험: Conditional Speculation, Draft Window, Drafter 비용 순서로 병목을 확인해요.
실행 조건: 서버 유휴 시간.
4. 미결 CUDA hot-path 변경 조사
대상: sampler.cu(+64), iq_kernels.cu(+10), native_mmvq.cu, head_proxy.cuh.
목표: 기존 Adamant 구현보다 Qwen3.8의 Prefill/Decode에 유리한 연산 경로를 발굴해요.
기대 이득: 미지. 실제 호출 빈도와 커널 실행 시간에 따라 결정돼요.
비용·리스크: 중간. Adamant가 이미 더 나은 구현을 가진 파일도 있을 수 있어요. 특히 native_mmvq.cu는 Adamant가 변경량 측면에서 앞서 있으므로 upstream 코드가 더 낫다고 가정하면 안 돼요.
선행 분석: 파일별 알고리즘 diff, Qwen3.8 호출 경로, sm_89/sm_86 컴파일 및 실행 가능성 확인.
검증: parity test, --quality 게이트, Nsight Compute 프로파일, 개별 커널 microbenchmark, E2E Prefill/Decode 비교.
채택 조건: 기존 구현보다 실제 성능이 개선된 파일만 독립 포팅해요.
5. Elastic KV Tail RAM 유지 정책
목표: 긴 컨텍스트에서 KV 데이터의 RAM/GPU 메모리 관리 정책을 개선해요.
기대 이득: 미지. 32K 초과 컨텍스트에서 메모리 이동 비용이나 Prefill/Decode 병목을 줄일 가능성이 있어요.
비용·리스크: 중간~높음. KV 데이터 복사 시점, 메모리 수명, GPU/Host 이동 정책이 달라져요.
선행 분석: upstream이 기존 no RAM copy until then 결론을 뒤집은 이유와 실제 구현 차이를 분석해요.
검증: --max-context > 32768에서 컨텍스트별 Prefill/Decode tok/s, Peak VRAM/RAM, KV 이동량, OOM 여부 비교. parity test와 --quality 게이트.
채택 조건: 장문 컨텍스트에서 실제 처리량 또는 메모리 효율이 개선될 때만 채택해요.
6. Mid-chain / Attention Chain 커널 조사
대상: mid_chain.cu, attn_chain_kernel.cuh, attn_chain_bound.cuh.
목표: sm_89/sm_86에서 사용 가능한 Attention 처리 최적화 후보를 발굴해요.
기대 이득: 미지. 실제 Attention hot path에 연결된다면 Prefill/Decode 개선 가능성이 있어요.
비용·리스크: 중간. 아키텍처 가드와 실제 호출 경로를 잘못 판단할 위험이 있어요.
선행 분석: __CUDA_ARCH__ 가드, CUDA 명령어 요구사항, 커널 launch 경로, Qwen3.8 연결 여부 확인.
검증: sm_89/sm_86 빌드, parity test, --quality 게이트, Nsight 프로파일, 동일 Attention 입력의 microbenchmark.
채택 조건: 두 아키텍처 중 실제 대상 GPU에서 실행되고 기존 커널보다 빨라야 해요.
7. CPU Expert Offload 작업 분배
대상: kTasksPerThreadAvx2.
목표: AVX2 환경의 CPU Expert 처리량과 GPU/CPU 오버랩 효율을 개선해요.
기대 이득: 미지. CPU offload가 병목인 경우 Prefill 또는 Verify 처리량 개선 가능성이 있어요.
비용·리스크: 낮음~중간. 작업량 조정에 따라 스레드 불균형이나 tail latency가 발생할 수 있어요.
선행 분석: Qwen3.8에서 실제 CPU Expert offload가 활성화되는 조건과 현재 CPU 작업 분배 병목을 확인해요.
검증: AVX2 작업 분배 기존 12와 upstream 8 비교, CPU Expert 처리량, 스레드별 작업량, CPU 사용률, P95 측정. parity test와 --quality 게이트.
채택 조건: CPU offload가 실제 병목이고 최종 처리량이 개선될 때만 채택해요.
8. Tier Policy Victim 최적화
목표: Expert eviction과 reload 비용을 줄여 Decode 처리량을 개선해요.
기대 이득: 미지. 캐시 hit 개선이 실제 재적재 감소와 tok/s 개선으로 이어지는 경우에만 유효해요.
비용·리스크: 중간. Adamant의 usage와 upstream의 looks_는 측정 사건이 달라 직접 대체할 수 없어요.
선행 분석: 동일한 Expert 요청 trace에서 양쪽 정책의 victim 선정 차이를 분석해요. upstream 상수는 sm_89/sm_86에 맞춰 재튜닝해야 해요.
검증: Cache hit ratio, eviction count, reload bytes, reuse distance, Decode tok/s. CPU 전용 정책 테스트, parity test, --quality 게이트.
채택 조건: Cache hit 증가만으로 채택하지 않고 실제 reload 감소와 tok/s 개선이 확인되어야 해요.
9. Budget Lend Room
목표: Expert와 complement/spares를 함께 고려해 RAM 예산과 Prompt Lend/Reclaim 정책을 개선해요.
기대 이득: 미지. 불필요한 reclaim, Expert 재적재 및 데이터 이동 감소 가능성이 있어요.
비용·리스크: 중간~높음. Resident 메모리 배치와 Lend/Reclaim 순서가 바뀔 수 있어요.
선행 분석: Adamant expert_source.cpp와 upstream 구현의 함수 단위 차이 및 기존 회귀 #342/#366의 원인을 확인해요.
검증: 동일 Resident workload에서 hit/reclaim/reload bytes, RAM Peak, OOM, Prefill/Decode tok/s 비교. parity test와 --quality 게이트.
채택 조건: 실제 메모리 이동이나 재적재 비용 감소가 성능 개선으로 이어질 때 채택해요.
10. Spin Wait 대기 정책
목표: GPU 대기 스레드의 CPU 점유를 줄이고 디코드 대기 효율을 개선해요.
기대 이득: 미지. CPU 사용률 감소 가능성은 있지만 Decode tok/s 개선은 미검증이에요.
비용·리스크: 낮음~중간. 짧은 GPU 대기에서 yield가 발생하면 오히려 지연이 증가할 수 있어요.
선행 분석: Adamant의 디코드 spin 3곳과 upstream spin_wait.hpp의 실제 대기 정책 차이를 확인해요.
검증: 일반 Decode와 Speculative Decode 분리, CPU 사용률, Context Switch, P95, tok/s 측정. parity test와 --quality 게이트.
채택 조건: CPU 점유 감소와 Decode 성능 유지 또는 개선이 동시에 확인되어야 해요.
11. Pool Park 대기 정책
목표: Worker 대기 및 재활성화 비용을 줄여 CPU/디코드 처리 효율을 개선해요.
기대 이득: 미지. 기존 Qwen3.8 NVFP4 측정에서는 사실상 중립이었으므로 추가 성능 개선 가능성은 불확실해요.
비용·리스크: 낮음~중간. Yield 빈도 및 Worker 재활성화 지연에 따라 성능이 악화될 수 있어요.
선행 분석: Adamant와 upstream pool.cpp의 park 정책 차이를 확인해요.
검증: CPU 사용률, Worker wake latency, Context Switch, P95, tok/s 비교. parity test, --quality 게이트.
채택 조건: 실제 Qwen3.8 워크로드에서 처리량 또는 CPU 효율이 개선될 때만 채택해요.
12. DXGI Pin Budget
목표: 실제 GPU 메모리 예산을 기반으로 Resident Pin 예산을 산정해요.
기대 이득: 정량 미확정. 현재 휴리스틱의 오차를 줄이고 Pin 실패나 불필요한 메모리 제한을 줄일 가능성이 있어요.
비용·리스크: 중간. iGPU와 RTX 4090의 LUID 선택 오류가 가장 큰 위험이에요.
선행 분석: pin_budget() 호출 경로, DXGI Adapter 선택, CUDA Device와 LUID 매핑을 확인해요.
검증: 실제 GPU NON_LOCAL 예산, Pin 성공률, Resident hit/reload 및 로딩 성능 측정. parity test, --quality 게이트.
구현 조건: Windows는 src/platform/ 심에 격리하고 Linux 구현은 유지해요.
채택 조건: 잘못된 예산 산정이 개선되고 실제 Pin/메모리 운영 성능에 이득이 있어야 해요.
13. Host VMM 및 Bounded Registration
목표: WDDM Host 메모리 등록 한계를 완화하고 Host Pin 관리 효율을 개선해요.
기대 이득: 미지. 대규모 Host 등록 시 안정성 및 데이터 전송 효율 개선 가능성이 있어요.
비용·리스크: 높음. VMM 매핑, NUMA 분할, 등록 및 해제 수명 관리에 영향을 줘요.
선행 분석: upstream vmm.cpp의 HOST_NUMA 분할, 페이지 등록 중복 방지, 기존 Adamant의 Host Pin 경로를 비교해요.
검증: 반복 등록/해제, 등록 실패 fallback, Peak RAM, 전송 시간, Resident Pin 동작 측정. parity test와 --quality 게이트.
구현 조건: DXGI와 별도 패치, Windows src/platform/ 심 유지, Linux 기존 구현 보존.
채택 조건: 실제 전송 또는 메모리 병목이 개선되어야 해요.
14. 단일 패스 Loader 최적화 검토
대상: core::LoadPlan, place_start, LoadProgress.
목표: 모델 로딩 과정의 불필요한 작업과 파일 읽기/배치 비용을 줄여요.
기대 이득: 미지. 현재 unbuffered 개선분과 중복되지 않는 추가 로딩 시간 단축 가능성이 있어요.
비용·리스크: 매우 높음. 약 899줄 규모의 구조 변경과 Adamant 전용 --ple-gguf, direct_upload 충돌이 있어요.
선행 분석: 기존 Loader와 upstream Loader의 단계별 처리 시간, 메모리 할당, 파일 읽기, 배치 순서를 비교해요.
검증: 모델 로딩 단계별 시간 프로파일, Cold/Warm 비교, Peak RAM, parity test, --quality 게이트.
채택 조건: 현재 Loader에서 병목이 확인되고 부분 포팅으로 해결되지 않을 때만 구조 통합을 검토해요.
15. Prefill CPU Take / ExpertTier CPU 오버랩 검증
대상: C9 prefill::cpu_take, C10 ExpertTier::start_cpu/finish_cpu.
목표: CPU Expert 연산과 GPU 연산의 오버랩을 통해 Prefill/Decode 처리량을 높일 가능성을 확인해요.
기대 이득: 미지. Qwen3.8 실행 경로에 실제 연결되어 있을 때만 개선 가능성이 있어요.
비용·리스크: 낮음~중간. 다른 모델 전용 기능을 잘못 가져오면 코드와 유지보수 비용만 늘어나요.
선행 분석: prefill::cpu_take의 hy4flash 전용 여부와 ExpertTier CPU 오버랩의 qwen4exp 미사용 여부를 실제 호출 체인으로 확인해요.
검증: 연결이 확인된 경우에만 CPU/GPU 오버랩 시간, Prefill tok/s, Decode tok/s, CPU 사용률을 측정해요. parity test와 --quality 게이트.
판정: Qwen3.8 미연결이면 포팅하지 않고 제외 상태를 유지해요.
16. Basalt Upstream 추가 최적화 발굴
목표: 기존 분석에 포함되지 않았지만 sm_89/sm_86에서 작동하는 Prefill/Decode 최적화 후보를 지속적으로 발굴해요.
기대 이득: 미지. 향후 가장 큰 성능 개선 후보가 여기서 나올 가능성도 있어요.
비용·리스크: 분석 비용 중간~높음. Blackwell 전용 코드, 다른 모델 전용 코드, Adamant가 이미 더 나은 구현을 가진 코드를 잘못 포팅할 위험이 있어요.
선행 분석: merge-base 이후 upstream 커밋을 기능별로 분류하고, 호출 체인·커널 실행 빈도·메모리 접근 패턴·아키텍처 가드를 확인해요.
검증: 후보별 독립 패치, parity test, --quality 게이트, Nsight 프로파일, E2E Prefill/Decode 비교.
채택 조건: sm_89/sm_86 호환성 및 Linux/Windows 동작을 확인하고 실제 성능 개선이 입증된 경우에만 채택해요.
비성능 지원 항목
17. exact_slots 캐시 용량 보장
목표: 명시적 Expert Cache 설정이 조용히 축소되는 문제를 방지해요.
기대 이득: 직접적인 Prefill/Decode 성능 개선 없음. 설정 예측 가능성과 오류 진단 개선.
근거 신뢰도: 기능 차이 코드 분석, 성능 이득 없음.
비용·리스크: 낮음. auto까지 시작 거부하면 호환성이 깨져요.
선행 분석: Phase 0-5에서 --expert-cache가 정확한 용량 보장인지 최대 허용량인지 확정해요.
검증: auto 축소 허용, 명시적 용량 확보 실패 시 거부, 요청/확보 슬롯 일치 테스트. parity test 및 --quality 게이트.
18. logprobs 기능 검토
목표: OpenAI 호환 API의 토큰별 확률 정보 제공 여부를 결정해요.
기대 이득: 성능 개선 목적 없음. API 기능 확장.
근거 신뢰도: 기능 결핍 코드 분석.
비용·리스크: 중간. Sampling 경로와 API 응답 구조 변경 가능성.
선행 분석: logprobs.cu의 Qwen3.8 연결 및 실제 API 요구사항 확인.
검증: API 기능 parity test, --quality 게이트, 기존 생성 경로 회귀 확인.
19. Windows 크래시 핸들러
목표: 비정상 종료 시 오류 코드, 주소, 현재 실행 위치 및 백트레이스를 확보해요.
기대 이득: 성능 개선 없음. 디버깅 시간 단축.
비용·리스크: 낮음~중간. SEH 및 terminate 처리와 기존 오류 처리의 충돌 가능성.
선행 분석: install_crash_handler()와 core::progress() 연동 확인.
검증: 의도적 예외 및 terminate 테스트, Windows/Linux 정상 실행 경로 회귀 확인.

공통 실행 원칙: 모든 성능 측정과 GPU 프로파일링은 서버 유휴 시간에만 진행해요. 각 변경은 독립 패치로 관리하고, sm_89/sm_86만 대상으로 해요. Windows 전용 구현은 src/platform/ 심에 격리하고 Linux 경로를 유지해요. 모든 성능 목표 패치는 parity test와 --quality 게이트를 통과한 뒤 실제 Prefill tok/s, Decode tok/s 또는 로딩 시간이 개선된 경우에만 채택해요.