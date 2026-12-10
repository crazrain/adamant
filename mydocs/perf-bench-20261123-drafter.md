# 드래프터 A/B — c5(8-gram) vs c1(trigram) (2026-11-23)

[← 성능 벤치 2026-11-23](perf-bench-20261123.md)

드래프터 변형 비교: `basalt.c5.exe`(suffix 8-gram 인덱스 추가, A4) vs `basalt.c1.exe`(trigram baseline).
베이스(엔진 커밋 자기 보고 + exe 내장 커밋 문자열로 확정): c1=`ae02da50`(리버트 `649f0cf4`+PROBE), c5=`38687ff0`(ae02da50+8-gram `1d22e195`+suffix-reset). **양쪽 리버트(프로덕션) 베이스** — 콘솔 수치 엔진 포함, prefetch 회귀 없음. exe mtime은 옮겨담기로 보존돼 빌드 시각과 무관하니 커밋 문자열로만 판정할 것.
IQ3_XXS + kv0, 무트래픽, 전 런 reused 0 / reasoning 0. 실행 `mydocs/perfbench_run.py <tag>`, 원본 `.tmp/perfbench-{c5,c1}.md`.

| 항목 | c5 (median min–max) | c1 (median min–max) | Δ(c5−c1) |
|---|---|---|---|
| prefill 4k | 3,065 (2,590–3,094) | 3,086 (2,596–3,109) | −0.7% |
| prefill 16k | 3,718 (3,296–3,720) | 3,688 (3,226–3,725) | +0.8% |
| prefill 32k | 3,652 (3,629–3,719) | 3,632 (3,630–3,706) | +0.6% |
| chat decode | 162.9 (154.1–164.9) | 158.1 (147.3–162.2) | +3.0% |
| agent decode | 165.7 (164.2–167.2) | 162.4 (159.9–164.0) | +2.0% |

판정: 프리필 동급(드래프터 무관, 정상). 디코드는 c5가 +2~3% 높지만 범위 겹침(agent: c5 min 164.2 ≈ c1 max 164.0).
서버 실트래픽 수용률 A/B(acc=: c5 76.0 n=184 vs c1 75.6 n=41, 차이 +0.4%±3.1%)와 일치 — **c5의 측정 가능한 디코드 이득 없음**.

greedy 동일성 게이트 **완료** (서버 중단 창, `ab-c1.bat`/`ab-c5.bat` → 루트 `ab-greedy.ps1`가 인자 반영):
- `ab-c1` 20:33 (`20261123-203316`): prod(`basalt.exe`) vs c1 → **PASS 256 tokens identical** (greedy, spec 4)
- `ab-c5` 21:55 (`20261123-215559`): c1 vs c5 → **PASS 256 tokens identical** (Flash-Next)
- 연쇄: **prod == c1 == c5 출력 동일** — c5 운영 승격의 출력 안전 확인. (참고: bat은 루트 ps1을 쓰고, mydocs 사본은 override 없는 낡은 버전이라 인자를 무시한다 — 게이트는 반드시 루트 ps1로.)

단 이건 null-that-kills-the-code가 아니다. 업스트림 `97bf1f16`는 **Qwen3.8-27B·33K·파일 편집**에서 518→595/555→626 tok/s(+15%, greedy 동일)를 실측하고, 1–3K는 노이즈라 명시. 즉 이득은 레짐 한정이고, 여기(null)는 Flash-Next·220K·재읽기 에이전틱이라 그 레짐이 아닐 뿐 — 코드 결함이 아니라 워크로드 불일치.
