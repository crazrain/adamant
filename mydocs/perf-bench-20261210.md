# 성능 벤치 2026-12-10 (Qwen4-35B-A3B MTP1209, 4090)

절차: `perf-bench` 스킬 / `mydocs/perfbench.py`, 방법론 원문 [perf-bench-20261121.md](perf-bench-20261121.md).
이전 기록: [perf-bench-20261209.md](perf-bench-20261209.md) (r6000 기준선 + floor), [perf-bench-20261208.md](perf-bench-20261208.md).

조건: 모델 `models\Qwen4-35B-A3B-Heretic-v3-KO-Gate-NVFP4-Q8-PLE_IQ4_NL-mtp1209.basalt` (updated MTP weights),
config `qwen4-35b-a3b-nvfp4-r6000-new.config`, 엔진 `0.2.1` commit `84329673df-dirty`,
exe `bin\basalt.floor7.exe` (12-10 09:48 빌드, 128,071,168 B).
플래그: `--kv int8`(`kv_resident 0`), `context 262144`, `--grammar on`(기본값), spec 8 / mtp_max 8 /
lookup 3, `--vram-reserve-mib 6000`, `--prefill-cpu-share 0.5`, `--degenerate-min 512 --degenerate-run 128`,
`--vision`(gpu0), 프로파일 40x256(+save), conversation cache 256 MiB·8 슬롯·16,384 토큰(디스크 65,536 MiB).
메트릭: expert_slots 8,029 / expert_cache 13,550 MiB / vram_free 6,026 / ram_experts 11,976 MiB,
`pcie_frac 0.55`, GPU 유틸 0%에서 시작.
태그 `20261210-f7b1209b` (r_0028–r_0043). 전 유효 런 `reused: 0`·`reasoning_tokens: 0`.
솔로: 8080 엔진 하나만 카드에 잡힘(21264), 8090 비어 있음. 벤치 중 유저 트래픽 간발:
`r_0002–r_0004`(88–91k prompt, 190.4–202.5 t/s)가 벤치 전후에 침범.

## 결과 (3회 중앙값, /metrics 서버 레코드)

| 항목 | t/s (min–max) | 12-09 r6000 (OLD pack, shape) | Δ | 12-08 NVFP4 기준선 (res1536) | Δ |
|---|---|---|---|---|---|
| prefill 4k | 6,583 (6,556–6,602) | 6,245 (4,632–6,283) | **+5.4%** | 6,281 (5,005–6,315) | +4.8% |
| prefill 16k | 6,446 (6,387–6,536) | 6,306 (5,315–6,315) | +2.2% | 6,319 (5,425–6,338) | +2.0% |
| prefill 32k | 6,456 (6,439–6,558) | 6,269 (6,257–6,279) | +3.0% | 6,158 (6,155–6,319) | +4.8% |
| chat decode (58t→512t) | 202.7 (202.5–202.9) | 192.4 (192.2–192.5) | **+5.4%** | 148.4 (148.0–148.8) | **+36.6%** |
| agent decode (34,509t→512t) | 203.3 (202.9–203.5) | 192.2 (192.1–192.3) | **+5.8%** | 149.3 (149.1–149.5) | **+36.2%** |

**판정: 디코드 202.7–203.3 t/s = 12-09 r6000 기준선(OLD pack) 대비 +5.4–5.8%, 프리필은 +2~5%.**
floor2 + MTP1209에서 보였던 "새 팩이 느리다" 얼굴이 floor7에서 사라졌다 — C안(mix 체인 직렬
verify 읽기 원복 + prefill draft K/V fp8 행 읽기 + 배선)이 새 팩에서 200선을 유지한다.
`pcie_frac 0.55`(테일 PCIe 직독 얼굴)인데도 hit 0.985–0.999, 203 t/s: 슬롯 8,029에서
테일 라우팅이 대가가 아니다. 프리필 4k의 콜드 런(6,556–6,602 전 구간)은 12-09의 3,817 콜드와
달리고 평탄하다.

## 벤치가 못 보는 것: 수렴 실패형 스핀

벤치 런은 `reasoning_effort: none` → `reasoning_tokens: 0` 전 구간. 서빙 측 thinking 케이스는
별도 확인(8090 프로브): `안녕`/64와 세 수 문제/512 모두 `finish=length`, content 비음,
`max tokens reached while thinking, no answer`. 추론은 반복이 아니라 비수렴(4-gram ×1,
단어 uniq 110/153): 정답(`2,4,6`)을 찾은 뒤에도 음수 조합을 계속 TRY하다 토큰 소진.
뺑뺑이 게이트(`degenerate-min 512 / run 128`)가 잡는 문자열 반복형과는 다른 종류.

## A/B: floor7 vs floor7b, 그리고 7c·7d (태그 `20261210-f7b1209c`, r_0044–r_0059)

조건: 위 절과 동일(8080 솔로, `r6000-new`, reserve 6000) + exe만 `basalt.floor7b.exe`
(12-10 10:15 빌드, 124,154,880 B, 엔진 commit `56b8d8f983-dirty` = `qwen4-pr58-full`
트리). 슬롯 8,030, `pcie_frac 0.55`. 태그 `20261210-f7b1209c`, 3회 중앙값, 전 런
`reused: 0`·`reasoning_tokens: 0`.
**판정: floor7b는 디코드 −8%(warm) / −11~12%(cold). 프리필은 평탄.** 두 빌드의 갈래:
`floor7.exe` = `adamant-floor` 워크트리(브랜치 `floor7b`, 엔진 commit `84329673df-dirty`),
`floor7b.exe` = 메인 트리 `qwen4-pr58-full`(엔진 commit `56b8d8f983-dirty`).
갈래점 `a93321b0c` 기준 양쪽 커밋 수: 메인 +3(`977e9a6c` fused read의 lr를 shape에서
옴김, `ffc658f3` serve 스테이징, `56b8d8f9` 노트), adamant-floor +37(mix 체인 `fd83219c`,
fp8 행 `befb5022`/`df75775d`, 직렬 hc 읽기 `84329673d`, 가드 `b729f2ff`, suffix
drafter `84a805a3` 등). 디코드 −16~26 t/s의 범인은 40개 전체 또는 그 중간의 하나
(추론: fused read의 lr 변경이 1순위 후보). 8090 프로브의
57~69 t/s는 느린 쌍둥이(175선)가 경합에 눌린 얼굴과 맞다.
- 서빙 유지값 = floor7. floor7b는 디코드에서 뒤처져 유지 후보가 아님.
  재실행(`20261210-f7b1209f`, r_0005–r_0019): chat 210.4(215.2–206.6), agent 208.3
  (207.2–209.3) — 런1의 202.7/203.3 대비 +4~5% = 서버가 데워진 얼굴. 3라운드
  (`20261210-f7b1209g`, r_0031–r_0045): chat 212.8(213.8–212.2), agent 211.8
  (212.3–211.5) — 드리프트 없이 평탄 = fully-warm 얼굴. warm 밴드 202.7~212.8.
  floor7b 격차(−10~13%)는 그대로 남는다.
- 7c(메인 트리 − `977e9a6c`, 태그 `20261210-f7c1209h`, r_0006–r_0021): chat 157.4
  (159.2–156.6), agent 157.9 (157.0–159.1) — 7b(186.4–187.7)보다 −15~16%. 되돌리면
  더 느려짐 → `977e9a6c`는 범인 아님, +26~29 t/s의 이득. 격차의 정체 = floor 쪽 32개
  (mix 체인·fp8 행·직렬 hc 읽기 등)가 속도 출처. 8080 빌드 29초(커널 1파일).
- 7d(floor 트리 `bb24e302` = 직렬 hc 읽기 + lr-from-shape 합동, 태그 `20261210-f7d1209i`,
  r_0006–r_0021): chat 213.1(214.5–211.7), agent 211.4(211.2–211.5) 평탄. 7의 최고선
  (9g: chat 212.8, agent 211.8)과 동률 = +0.3/−0.4 소음 → 직렬 읽기 위에선 lr 추가분 ~0.
  분해: 직렬 읽기 +25~46 t/s, lr-from-shape는 직렬 읽기 없으면 +29(7c→7b), 위에선 포화.
  7b(187)의 격차 = 직렬 읽기 세대 부재. 7d 스탬프 `bb24e302b5` 클린, 크기 128,071,168
  = floor7와 동일. 부수: 메인 트리 `moe_fp4.cu`(untracked)가 7d 실험 중 floor 버전으로
  남아 다음 메인 빌드에 섞임.
  왕복 관찰(9i·9j·9k·9l): 에피소드 내 단조 213.1→207.8→206.9→203.4. 7의 에피소드
  (202.7→210.4→212.8)와 거울 = 얼굴이 에피소드 상태의 함수. 7d 1라운드 ≈ 7 말단,
  7d 4라운드 ≈ 7 첫라운드 → 동률 판정 유지. 라운드 한 장으로 exe 판별 불가.
- 재실행 2라운드(태그 `20261210-f7b1209d` r_0038–r_0052, `20261210-f7b1209e`
  r_0067–r_0081): dk 186.4–187.7 전 30 런 평탄, pp 6,344–6,585. 런1의 175–182 =
  서빙 직후 콜드 얼굴. floor7의 203도 서버가 데워진 상태에서 잰 것 → warm 대 warm = −8~12%.
- chat decode 프리필 중앙값 491 = 58 토큰 프롬프트의 런1 콜드(186) 자국.

## 각주

- chat decode 프리필 중앙값 541 t/s = 58 토큰 프롬프트의 런1 콜드(202) + 런2–3(541/551).
- 서빙 라이브 세션(90,942t prompt)도 202.5 t/s: 벤치 중앙값과 동일 얼굴.
- 엔진 커밋 둘 다 `-dirty` = 빌드 시 워킹트리 패치(배선·스테이징) 미커밋.
- 출처: `/metrics` 요청 레코드 `r_0028–r_0059`, `engine.log`(f644e4bd27d3dd8b)의
  `decode timing`·`resident RAM`·`expert cache auto` 줄.
