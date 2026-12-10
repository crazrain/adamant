---
name: perf-bench
description: >-
  사용사가 "성능 측정", "벤치 돌려", "프리필 챗디코드 에이전트디코드 측정", "perfbench"
  또는 prefill/chat decode/agent decode 성능을 재라고 하면 그대로 실행한다.
  adamant 서버의 OpenAI 엔드포인트에 표준 워크로드를 보내고 /metrics 서버 레코드로만 판정하는
  확정 절차. 서버 실행 중에도 동작하며 GPU 독점이나 서빙 중단을 요구하지 않는다.
---

# adamant 성능 벤치 (prefill / chat decode / agent decode)

방법론의 원문: `mydocs/perf-bench-20261121.md` (재현 규칙 §). 결과 기록 문서:
`mydocs/perf-bench-<YYYYMMDD>.md` (같은 날 재측정은 같은 문서에 절 추가).

## 전제 (실행 전 확인할 것)

1. 서버 실행 중: `curl -s http://192.168.55.105:8080/metrics` 이 JSON을 낼 것.
   서버가 없으면 벤치 불가 — 엔진 독점 벤치(basalt-bench)는 서빙 중단을 요구하므로 이 스킬의 범위가 아니다.
2. GPU 경쟁 확인: 사용자가 게임/다른 GPU 작업을 하고 있지 않은 것. 경쟁 중이면 측정하지 말고
   사용자에게 확인받는다 (수치가 오염되지만 서버 로그는 계속 쌓인다).
3. 동시 트래픽: 판정 전후 `/metrics` 레코드 간격으로 간섭을 확인한다. 레코드 매칭은
   prompt_tokens 허용범위를 좁게(±20%) 잡아 남의 요청을 집지 않는다.

## 실행

```bash
PERFBENCH_TAG=<YYYYMMDD>-<조건태그> python3 mydocs/perfbench.py
```

- 실행은 **`async: true` + `timeout: 0`** (이름 없는 백그라운드 잡). 기본 상한은 120초인데
  벤치가 2~3분이므로 상한을 제거하지 않으면 에이전트 디코드에서 잘린다 (실측 2026-11-23).

**절대 규칙 — 측정 중 무활동:** 벤치를 띄운 순간부터 완료 통보가 올 때까지 **어떤 명령도
실행하지 않고 아무 작업도 하지 않는다.** 병렬 ssh 확인, 다른 파일 작업, poll 전부 측정
노이즈가 된다 (사용자 지시 2026-11-23). 응답을 끝내고 통보를 조용히 기다린다.

- 스크립트: `mydocs/perfbench.py` (수정 금지에 가까움 — 방법론이 스크립트에 박혀 있다.
  바꾸면 `perf-bench-20261121.md`의 재현 규칙과 함께 갱신할 것).
- `PERFBENCH_TAG`는 캐시 무효화용 nonce 접두사. **매 실행마다 새 태그**를 쓴다
  (예: `20261123-pleoff`, `20261123-iq4`). 같은 태그 재사용은 conversation cache
  히트로 `reused: 0`이 깨져 측정이 무효가 된다.
- 조건(양자화, PLE, 플래그)을 바꾸면 새 태그 + 새 조건 명시. 그 날 표가 그 조건의 기준선이 된다.

## 스크립트가 지킨다는 것 (결과 판독 시 확인할 것)

- temp 0 / top_p 1 / seed 1 / 추론 off (`reasoning_tokens: 0` 전 런) / 512 토큰 캡 / 워밍업 1회 제외
- 케이스별 nonce 접두사 + 고정 코퍼스(repo docs 이어붙이기)로 캐시 무효화 — **전 런 `reused: 0` 확인**
- 판정은 `/metrics` 서버 레코드(`prompt_ms`, `decode_tok_s`)의 3회 중앙값. 클라이언트 wall은 참고용
- 5개 항목: prefill 4k/16k/32k(1t 생성), chat decode(39t→512t), agent decode(34,105t→512t)

## 판정 보고

1. 표: 항목별 중앙값 (min–max). 런이 3개 미만이면 유효 런 수를 명시한다.
2. 베이스라인과 비교 Δ%. 기준선(2026-11-22, IQ3_XXS + 결정화 정책, `--ple-gguf` 없음):
   prefill 4k 2,889 / 16k 3,585 / 32k 3,541 t/s, chat decode 172.2, agent decode 165.5 t/s.
   조건을 바꿔 재측정한 날은 그 날 표를 새 기준선으로 `mydocs/perf-bench-*.md`에 남긴다.
3. 이상치(외부 요청 간섭, 콜드 outlier)는 표 아래 각주로 근거(id, prompt_tokens)와 함께 적는다.
4. 결과를 `mydocs/perf-bench-<날짜>.md`에 기록하고 커밋은 사용자 승인 후.

## 함정 (실측으로 확인된 것)

- 클라이언트 wall 시간으로 판정하지 말 것 — 단일 슬롯 큐 대기가 섞인다(wall 21s인데 decode 150 t/s 사례).
- 서버 재시작 직후 첫 런은 콜드다 — 워밍업 제외로도 남으면 각주로 분리한다.
- `reasoning_tokens`가 0이 아니면 그 런은 폐기(서버 기본 추론 예산 688. 스크립트가 `reasoning_effort: none`을 보낸다).
- 코퍼스가 32k 타깃(117,400자)보다 짧아지면 스크립트가 assert로 죽는다 — docs를 줄일 때 주의.
