# BRIDGE-REQ: iq34-recommend-20261123

## 질문

Qwen3.8-Flash-Next MoE (48 expert layer, 라우티드 expert을 VRAM cache + pinned RAM 계층으로 서빙)를 RTX 4090 24GB + RAM 64GiB 단일 GPU에서 돌린다. expert 양자화 팩 두 개 중 어느 것을 기본으로 쓸지 추천해줘. 이미 실측한 데이터가 아래니, 그 데이터에 기반해서 답하고 필요하면 추가 실험을 제안해줘.

## 실측 벤치 (2026-11-23, 같은 날 같은 머신, basalt.exe 동일 바이너리)

공통 구성: kv-resident 0 + vram-elastic false + expert profile + vram-reserve-mib 1536 + max-context 262144, 클린 시동, 항목 3회 중앙값 (min–max), /metrics 서버 레코드 판정, 전 런 reused 0 / reasoning 0.

| 항목 | IQ3_XXS | IQ4_XS | iq4 대비 iq3 |
|---|---|---|---|
| prefill 4k | 3,087 (2,636–3,091) | 2,709 (2,369–2,721) | +14% |
| prefill 16k | 3,697 (3,354–3,793) | 3,590 (3,194–3,590) | +3.0% |
| prefill 32k | 3,725 (3,685–3,775) | 3,573 (3,572–3,577) | +4.3% |
| chat decode (39t→512t) | 166.0 (155.6–172.4) | 143.2 (131.3–146.6) | +16% |
| agent decode (34,105t→512t) | 178.5 (171.9–188.6) | 147.7 (141.8–149.8) | +21% |
| expert cache 슬롯 | 8,100 | 6,695 | |

## 운영 실측 차이

- IQ4_XS: expert complement 55.2 GiB page-lock 시도 — RAM 64GiB에 딱 붙어 `page-locking refused (out of memory)`가 상시 발생, working-set minimum + VirtualLock 폴백으로 54.6 GiB 잠금. 클린 시동(고아 프로세스 없음)에서만 안정, 엔진 크래시 후 재부팅 필요
- IQ3_XXS: complement 40.4 GiB — 여유 있음. 오늘 크래시 0회
- 오늘 발견한 회귀/버그 두 개, 둘 다 iq4에서만 증상:
  1. kv-resident 32768 (KV 스트리밍) → iq4 디코드 −34% (93/98 t/s), iq3은 무증상 (166/178 유지). 이유: iq4는 디코드가 pinned-swap 바운드라 스트리밍 비용이 직결, iq3은 swap 경로가 가벼움
  2. vram-elastic true → 32k prefill에서 `wait abort word: out of memory` 크래시 (iq4). 원인 사슬 확정: elastic ON이 elastic KV를 끄고 KV 풀 전량 백업(+3.4 GiB) → hyper-connection staged-read 체크 할당 실패(경고) → plain read 폴백 → 첫 32k prefill OOM. 41개 엔진 세션 로그에서 hc 체크 실패가 크래시와 8/8 완전 일치. iq3은 이 경로에서 크래시 없음
- 두 팩 모두 per-layer mixed quantization (IQ2_S~Q5_0 혼합)의 user-defined 팩

## 없는 것 (추측하지 말 것)

- 두 팩의 PPL/KLD vs BF16 실측 품질 수치가 아직 없다. IQ4_XS가 IQ3_XXS보다 품질이 좋다는 것은 양자화 원리(4.5 vs 3.445 bpw) 기반 추정일 뿐 실측 아님

## 답에 포함할 것

1. 기본 추천 (iq3 / iq4 / 용도 분리)과 그 근거 — 위 실측 데이터에 묶어서
2. 품질 차를 실측으로 결정하려면 어떤 측정이 최소인가 (우리는 PPL/KLD vs BF16, 디코드 경로 게이트 도구 보유)
3. iq3으로 통일할 경우 버려지는 것이 무엇인지 정직하게
