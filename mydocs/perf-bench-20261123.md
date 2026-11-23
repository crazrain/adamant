# 성능 벤치 2026-11-23 (IQ3 순수 + prefetch 배칭 빌드)

절차: `perf-bench` 스킬 / `mydocs/perfbench.py`, 방법론 원문 [perf-bench-20261121.md](perf-bench-20261121.md).

조건: 서버 `8c69b53c1ea0` (prefetch 배칭 패치 포함), `iq3_xxs_config.json`,
`--ple-gguf`/`--ple-row-cache` 없음, `--kv int8 --kv-resident 32768`, 4090 100W.
태그 `20261123-iq3plain2` (r_0064–r_0080). 전 유효 런 `reused: 0`·`reasoning_tokens: 0`.

## 결과 (3회 중앙값, /metrics 서버 레코드)

| 항목 | t/s (min–max) | 11-22 기준선 | Δ |
|---|---|---|---|
| prefill 4k | 2,920 (2,830–2,935) | 2,889 | +1.1% |
| prefill 16k | 3,706 (3,622–3,740) | 3,585 | +3.4% |
| prefill 32k | 3,636 (3,624–3,708) | 3,541 | +2.7% |
| chat decode (44t→512t) | 173.8 (152.8–174.4) | 172.2 | +0.9% |
| agent decode (34,110t→512t) | 172.0 (170.1–180.6) | 165.5 | +3.9% |

**판정: 11-22 기준선과 노이즈 범위(±4%) 내 동일.** prefetch 배칭 패치는 서빙 경로 무영향 —
패치 성격(로딩 시 디스크 읽기 동시성)과 일치. PLE off 상태는 기준선과 같은 조건.

## 각주

- 1차 시도(`20261123-iq3plain`, r_0042–r_0058)는 120초 상한으로 에이전트 디코드 중 중단.
  그 agent run2(r_0058)는 외부 요청 오염(프롬프트 54,861t·reused 53,265·reasoning 303 —
  우리 논스 아님)으로 폐기. 2차 전문 재실행만 위 표에 사용.
- prefill_16k run3(r_0071): 클라이언트 wall 24.3s vs ttft 4.44s — 스트리밍/큐 대기 이상.
  서버 레코드 프리필 3,622 t/s는 정상 범위라 중앙값에 영향 없음.
- chat decode run1(r_0075) 152.8 t/s: 32k 프리필 직후 첫 디코드 런, 중앙값 제외로 흡수.

## IQ4_XS 재측정 (같은 날, 태그 `20261123-iq4`, r_0004–r_0022)

서버 iq4 재시작 후 측정 (`8c69b53c1ea0`, prefetch 빌드). 티어 상태: expert_slots 6,565
(전부 VRAM, 15,339 MiB = expert_total 24,576의 26.7%), `vram_free` 1,536 MiB, elastic on.
전 유효 런 `reused: 0`·`reasoning_tokens: 0`.

| 항목 | 11-23 iq4 (min–max) | 11-21 iq4 | Δ | 11-23 iq3 | iq4/iq3 |
|---|---|---|---|---|---|
| prefill 4k | 1,681 (1,599–1,701) | 2,449 | **−31.4%** | 2,920 | 0.58 |
| prefill 16k | 3,332 (3,012–3,363) | 3,536 | −5.8% | 3,706 | 0.90 |
| prefill 32k | 3,439 (3,424–3,503) | 3,577 | −3.9% | 3,636 | 0.95 |
| chat decode | 89.2 (80.8–95.8) | 139.4 | **−36.0%** | 173.8 | 0.51 |
| agent decode | 99.2 (94.3–100.2) | 146.7 | **−32.4%** | 172.0 | 0.58 |

### 판독

- **iq4 디코드가 11-21 대비 −32~36% 후퇴.** 같은 기간 iq3은 무변화
  (11-21 177.6/172.1 → 11-23 173.8/172.0, 노이즈 내) — 후퇴는 iq4 경로 전용.
- 두 iq4 측정 사이 서버 경로 변경은 11-22 결정화 정책(`408e8373`, 추측 창 선택이
  실측 라운드 시간을 안 읽는 `DraftPolicy(timed=false)`로 확정)과 11-23 prefetch
  배칭뿐. prefetch는 로딩 전용이고 iq3이 같은 빌드에서 기준선과 동일하므로,
  **용의자는 결정화 정책의 추측 경로** — timed 정책은 iq4의 낮은 수락률에 맞춰
  창을 줄였지만 untimed 정책은 창 크기별 고정 원가만 쓴다. iq4는 11-22에
  재측정되지 않아 이 회귀가 그날 잡히지 않았다.
- iq4 4k prefill −31%는 추측 경로로 설명 안 되는 별개 항목 (프리필은 드래프트 무관).
  드래fter VRAM 점유(오늘 `vram_free` 1,536 MiB) 등 컨파운드로 남는다.
- iq4의 iq3 대비 열위는 11-21(−17~27%)보다 확대 (−42~49%).
- 각주: 4k run2 wall 18.9s, 16k run1 wall 34.9s (ttft 정상) — 클라이언트 측
  스트리밍 스톨 재현, 서버 레코드 판정이라 무영향.

## 원인 추적 (같은 날)

1. **중복 엔진 발견·제거**: iq4 서버와 같은 초(11:02:38)에 `ba.bat`로 뜬
   basalt.exe(PID 7584, iq3 config)가 GPU를 공유 중이었음 (조상: 대화형 pwsh 콘솔 —
   사용자 실행). `taskkill` 후 `20261123-iq4-clean` 태그 재벤치:
   prefill 4k 1,701 / 16k 3,332 / 32k 3,409, chat decode 87.5, agent decode 99.1 —
   **경쟁 측정과 차이 없음. 경쟁 가설 기각.**
2. **서버 메트릭 실측**: 디코드 런 전부 `pcie_share 0.0`·`ssd_share None` —
   expert 트래픽 전부 VRAM, 미스 없음. 드래프트 수락률 72~82% 정상.
   expert 캐시 가설 기각.
3. **빌드 차이 대조**: 11-21 iq4 측정(139.4) 이후 서빙 경로 변경은
   `408e8373`(untimed draft policy) **하나뿐** — plan_reserve/unbuffered는 11-21
   바이너리에 이미 포함, prefetch·tier plan은 로딩 전용.

**현 시점 유력 원인: untimed draft policy** (유일한 서빙 경로 차이 + iq4 전용
회귀와 정합 — iq4는 검증 원가가 커서 고정 원가 모델의 창 선택 오류가 디코드로 직결,
iq3은 무감각). 미스·경쟁·설정 차이는 실측으로 배제됨.

**액션 (A/B, 재시작 1회)**: iq4 기동 커맨드에 `--spec 0` 추가 후 재시작 → 벤치.
`--spec 0`은 드래fter 미로딩·lookup off·1토큰 창 (`normalize_speculation_options`).
판정축은 **X(spec 0) vs 87.5(untimed spec ON, 클린 GPU, 같은 날)** — 139.4는
timed 정책 시절 수치라 판정 기준이 아니라 정책 수정 후 복구 목표치다.
- X ≥ 87.5 → untimed 추측의 순이득이 0 이하 = 정책 확정 → 정책 수정(프론티어) 진행.
- X ≪ 87.5 → 추측은 이득 = 정책 무관. 11-21 모델 파일/설정 대조로 전환.

## iq4 최종 확정 (12:50, 태그 20261123-iq4-n100-elastoff)

구성: `basalt-n100.exe` (11-21 빌드) + IQ4_XS + `kv-resident: 0` + `vram-elastic: false`
+ `vram-reserve-mib: 1536` + `max-context: 262144`, 재부팅 후 클린 시동, 슬롯 6,679.

| 항목 | 중앙값 (min–max) | 11-21 iq4 | Δ |
|---|---|---|---|
| prefill 4k | 2,685 (2,368–2,698) | 2,449 | +9.7% |
| prefill 16k | 3,577 (3,187–3,590) | 3,536 | +1.2% |
| prefill 32k | 3,554 (3,522–3,594) | 3,577 | −0.6% |
| chat decode | 140.1 (130.1–140.8) | 139.4 | +0.5% |
| agent decode | 139.2 (138.7–145.0) | 146.7 | −5.1% |

전 런 reused 0 / reasoning 0. 각주: r_0027 wall 30.4s이나 서버 레코드 prefill 3,590 정상(큐 대기),
r_0019 워밍업 제외.

결론:
- 11-21 agent decode 139.4 재현 (139.2). 원인은 `kv-resident: 32768` — KV가 VRAM을 빼앗아
  expert cache가 축소되던 것. iq3은 expert가 작아 무증상, iq4만 −37% 회귀.
- `vram-elastic: false`가 prefill 스크래치 OOM(`prefill mmq: quantize` / `prefill copy_i32`)
  해결 — elastic이 cache를 추정치 너머로 키워 예약을 잠식했다. 32k/34k prefill 6회 무크래시.
- 크래시 후 재시동은 슬롯이 줄어든다(6,081→5,545, 디코드 87–107). iq4 수치는 클린 시동에서만.
- 미결: 현행 basalt.exe + elastic off 동일 성능 여부 (n100 전용인지 확인 필요).

## basalt.exe + kv-resident 32768 (13:20, 태그 20261123-iq4-exe-kv32768)

구성: `basalt.exe` (현행) + IQ4_XS + `kv-resident: 32768` + `vram-elastic: false` + profile 복원,
슬롯 6,559.

| 항목 | 중앙값 (min–max) | n100+kv0 | Δ |
|---|---|---|---|
| prefill 4k | 1,738 (1,571–1,742) | 2,685 | −35% |
| prefill 16k | 3,316 (3,020–3,349) | 3,577 | −7% |
| prefill 32k | 3,455 (3,434–3,507) | 3,554 | −2.8% |
| chat decode | 92.8 (80.0–93.3) | 140.1 | −34% |
| agent decode | 97.8 (96.1–100.5) | 139.2 | −30% |

판정: kv32768 → 93/98 = 오전 회귀 구간 재현. **원인 kv-resident 확정, 바이너리 무관.**
각주: prefill 4k는 런 중 hit rate 하락(0.815→0.208) 동반 콜드; r_0011/r_0013 wall 38–41s는
큐 대기(서버 레코드 3,349/3,316 정상).

미결(마지막 칸): basalt.exe + kv0 + elastic off — 140 재현 시 프로덕션 config 확정.

## basalt.exe + kv-resident 0 — 프로덕션 확정 (13:40, 태그 20261123-iq4-exe-kv0)

구성: `basalt.exe` (현행) + IQ4_XS + `kv-resident: 0` + `vram-elastic: false` + profile,
슬롯 6,695.

| 항목 | 중앙값 (min–max) | 11-21 iq4 | Δ |
|---|---|---|---|
| prefill 4k | 2,709 (2,369–2,721) | 2,449 | +10.6% |
| prefill 16k | 3,590 (3,194–3,590) | 3,536 | +1.5% |
| prefill 32k | 3,573 (3,572–3,577) | 3,577 | −0.1% |
| chat decode | 143.2 (131.3–146.6) | 139.4 | +2.7% |
| agent decode | 147.7 (141.8–149.8) | 146.7 | +0.7% |

2×2 완성: kv32768 = 93/98 (회귀), kv0 = 140–148 (정상), 바이너리 무관.
**프로덕션 config: kv-resident 0 + vram-elastic false + profile + reserve 1536 + ctx 262144.**
각주: r_0012/r_0014 wall 29–31s 큐 대기(서버 레코드 3,590/3,577 정상).

## iq3 + kv-resident 0 (14:10, 태그 20261123-iq3-kv0)

구성: `basalt.exe` + IQ3_XXS + `kv-resident: 0` (elastic은 기준선과 동일 유지), 슬롯 8,100.

| 항목 | 중앙값 (min–max) | 11-22 iq3 (kv32768) | Δ |
|---|---|---|---|
| prefill 4k | 3,087 (2,636–3,091) | 2,889 | +6.9% |
| prefill 16k | 3,697 (3,354–3,793) | 3,585 | +3.1% |
| prefill 32k | 3,725 (3,685–3,775) | 3,541 | +5.2% |
| chat decode | 166.0 (155.6–172.4) | 172.2 (159.0–179.4) | −3.6% (범위 중복) |
| agent decode | 178.5 (171.9–188.6) | 165.5 | +7.9% |

판정: iq3도 kv0 순이익 (히트율 0.81→0.86). **kv-resident 0을 전 모델 공통 config로 권장.**
각주: r_0017 wall 12.9s 큐 대기(서버 레코드 3,697 정상), r_0019 wall 17.7s 콜드.

## 콘솔 수치 엔진 배포 후 (16:3x, 태그 `20261123-console-new`/`-new2`) — 오염, 판정 보류

구성: `basalt.exe` `652c0d96` (콘솔 수치 XSLOT/XMAP/CONV 포함) + IQ4_XS + kv0 + elastic off,
슬롯 8,105. 런 중 히트율 0.78–0.86 (cpu share 14–22%, pcie 0.0).

| 항목 | new1 | new2 | 13:40 기준선 | Δ(new2) |
|---|---|---|---|---|
| prefill 4k | 2,629 | 2,978 | 2,709 | +9.9% |
| prefill 16k | 3,525 | 3,699 | 3,590 | +3.0% |
| prefill 32k | 3,706 | 3,646 | 3,573 | +2.0% |
| chat decode | 127.9 | 129.1 | 143.2 | −9.8% |
| agent decode | 128.3 | 130.0 | 147.7 | −12.0% |

**판정 보류**: 측정 중 외부 트래픽 실측 — 벤치 직후 히스토리에 에이전트 세션 레코드
(r_0128–r_0135, 프롬프트 154k–158k t, reused 15만+, 1분에 8건)가 우리 논스 런과 interleaving.
디코드 수치는 오염으로 본다. 히트율 0.78–0.86은 13:40 기준선과 실측 대조하지 않음.
그리디 동일성 A/B(구/신 토큰 일치)와 깨끗한 창에서의 재측정으로 확정 예정 — 준비 완료:
구 바이너리 `bin\Release\basalt-old.exe` (7807b5f2 빌드), 신 `bin\Release\basalt.exe` (652c0d96),
`ab-greedy.ps1` dry-run 통과.
