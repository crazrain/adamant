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
태그 `20261210-f7b1209b` (w_0028–r_0043). 전 유효 런 `reused: 0`·`reasoning_tokens: 0`.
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

## 각주

- chat decode 프리필 중앙값 541 t/s = 58 토큰 프롬프트의 런1 콜드(202) + 런2–3(541/551).
- 서빙 라이브 세션(90,942t prompt)도 202.5 t/s: 벤치 중앙값과 동일 얼굴.
- 엔진 `commit 84329673df-dirty` = 빌드 시 워킹트리 dirty (floor7b 배선 패치 포함, 미커밋).
- 출처: `/metrics` 요청 레코드 `r_0028–r_0043`, `engine.log`(f644e4bd27d3dd8b)의 `decode timing`·
  `resident RAM`·`expert cache auto` 줄.
