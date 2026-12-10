# Basalt VRAM / RAM 아끼기 — 카드와 호스트는 별도 레버

> 이 문서는 GPU VRAM과 서버 프로세스 RAM만 다룹니다. 에이전트 기억(memory tool)과는 무관합니다.

`docs/`의 영문 설정 표([configuration/index.md](../docs/configuration/index.md))를 이 기계 기준으로 정리한 노트입니다.
카드는 카드고 호스트 RAM은 호스트 RAM입니다. 한쪽을 줄이는 설정이 반대쪽을 먹는 경우가 많으니, **막혀 있는 쪽만** 건드립니다.

설정을 주는 법: engine flag는 command line에 `--이름 값`, config 파일에서는 `engine` 블록(전 모델 공통)이나 모델 entry에
앞의 `--`만 뺀 이름으로 씁니다. 우선순위는 command line → config → 기본값이고, config에 모르는 키가 있으면 **시작 자체가 멈춥니다**.

## 먼저 지금 사용량을 읽는다

뭘 바꾸기 전에 이 런이 얼마를 먹었는지 확인합니다. [stats page](../docs/running.md#the-stats-page)(서버 주소, 1초 갱신)와
시작 로그에 다 나옵니다.

| 어디 | 라인 / 필드 | 읽는 법 |
| --- | --- | --- |
| 시작 로그 | `VRAM reserve_mib=… expert_slots=…`, `expert_cache_mib=… expert_cache_full_mib=… vram_free_mib=…` | expert cache가 카드를 얼마 삼켰는지 |
| 시작 로그 / `/metrics` | `arena_mib=…` | expert의 호스트 RAM 복사본 크기 |
| 시작 로그 | `RAM floor X GiB of N GiB free` | [memory floors](../docs/running.md#memory-floors) |
| 시작 로그 | `elastic KV: …` | 32,768셀 이상에서 자동으로 도는 KV 백오프 |
| `/metrics` | `expert_cache_mib`, `expert_slots`, `vram_free_mib`, `arena_mib`, `kv`, `context`, `conversation_cache_*`, `spill` | 서빙 중 같은 수치 |

서버는 expert arena 옆에 RAM이 약 6 GiB 미만으로 남으면 시작할 때 경고합니다 (`warn_tight_ram`, [serve/server.py:56](../serve/server.py)).

### 이 기계 (RTX 4090 24 GB / RAM 96 GB, Qwen3.8-FN-UD-IQ3_XXS, 2026-11-20 실측)

```
expert_cache_mib 15199   expert_slots 6479   vram_free_mib 2002   → 카드 거의 포화, expert cache가 남는 걸 다 삼킨 상태
arena_mib        54518   kv int8   max_context 262144   spec 8     → RAM은 resident expert 복사가 약 53 GiB
free RAM 약 21.7 GB                                                 → resident-budget-gib가 1번 레버
```

## VRAM을 줄이는 레버

| 설정 | 기본 | 동작 | 대가 |
| --- | --- | --- | --- |
| `expert-cache` | `auto` | `auto`는 weights·session·reserve 후 **남는 VRAM을 전부** 씁니다. 숫자를 주면 그 개수만 resident. | 나머지는 스트리밍 → 느려짐. **카드 쪽 1번 레버** |
| `vram-reserve-mib` | 700 (slot이 적으면 300으로 하향) | 메인 카드에 graph·scratch·head용으로 비워두는 VRAM. Windows/WSL2 최소 256. | expert cache가 그만큼 줄어듦 |
| `max-context` | 8192 | KV/state 용량. 캐시가 이 값에 비례해 큼. | 원하는 것보다 짧은 컨텍스트 |
| `kv` | `fp16` | `int8` 반으로. `q4_0`은 그 반(회전 후 4bit). `k8v4`는 K int8 + V 4bit로 셀당 816 B (int8은 1,056 B). | `q4_0`·`k8v4`는 **정밀도에 영향** ([측정 비용](../docs/precision/qwen38-flash-next.md#measured-costs)) |
| `kv-resident` | 0 | QSA 레이어당 N셀만 카드에, 전체 K/V는 pinned RAM. "the freed VRAM goes to expert slots" (최소 20,480) | **RAM을 씀**, `k8v4`와 함께 못 씀 |
| `parallel`, `slot-full-context` | 1, off | slot마다 자기 KV. `slot-full-context`는 매 slot에 전체 `max-context` = N배 KV | 절대 켜지 말 것 |
| `vram-elastic` | off | expert cache를 세그먼트로 나눠 요청 사이에 `POST /v1/vram`로 VRAM을 빌려줌 | 세그먼트 오버헤드, 유휴 시에만 |
| `peer-reserve-mib` | 600 | 두 번째 카드가 expert tier로 쓸 때 남기는 VRAM | 2장 이상일 때만 해당 |

32,768셀을 넘기면 KV는 자동으로 elastic입니다 — 시작 시 32,768셀만 확보, 요청이 원하면 expert cache에서 빌리고 반환, 유휴 대화의
KV는 15초 후 RAM으로 이동. [상세](../docs/models/qwen38-flash-next.md#memory)

## RAM을 줄이는 레버

| 설정 | 기본 | 동작 | 대가 |
| --- | --- | --- | --- |
| `resident-budget-gib` | auto(들어가는 만큼) | RAM에 올리는 expert를 GiB로 상한, 뜨거운 것부터. floor 아래로 내려가면 거부하며 **최대 safe 값을 알려줌** | 차가운 expert는 파일에서 읽음. **RAM 쪽 1번 레버** |
| `mmap-experts` | off | resident RAM 복사를 통째로 포기하고 file mapping(OS page cache)으로 | 여기선 가장 큰 속도 비용, cold/warm 편차 큼 |
| `resident-experts` | profile 있으면 on | help에 직접 "the **low-RAM** resident mode"라고 적힌 모드. off면 plain `mmap`으로 폴백 | 더 느림 |
| `resident-cpu-experts` | `resident-experts`가 내포 | mmap + static profile에서 카드가 안 잡는 expert를 ordinary RAM에 붙잡음 | 꺼야 RAM이 돌아옴 |
| `ram-reserve-mib` | 2048 | 시스템용으로 비워두는 RAM. expert tier는 "그 위"만 가져가고 serving RAM guard가 지킴. `0`은 guard off | 너무 작게 두면 engine이 거부하거나 스톨 |
| `prefill` | `auto` | page-locked 프롬프트 버퍼(PLE rows 포함)가 **가장 큰 chunk** 기준으로 RAM을 붙잡음 → `auto:8192`로 낮추면 보유량 감소. 출력 동일 | chunk 증가 → prefill 느려짐 |
| `prompt-cache` | 6 | 대화 checkpoint 개수, **개당 약 118 MB RAM**. `0`이면 매 프롬프트 처음부터 읽음 | prefill 시간 폭증 |
| `prompt-cache-every` | 16384 | 새로 읽은 토큰 N마다 추가 checkpoint(RAM 전용). `0` = off | 긴 프롬프트 내부 재읽기 |
| `prompt-cache-root` | 2048 | 긴 system prompt 끝에 checkpoint. `0` = 만들지 않음 | system prompt 재읽기 |
| `conversation-cache-mib` | 0 (off) | park된 대화용 RAM 예산. off면 아무것도 안 씀 | 켜면 park 속도 얻는 대신 RAM |
| `conversation-cache-disk-mib`, `conversation-cache-dir` | 0, 모델 cache 폴더 | RAM 대신 **disk**에 park. ≥8192 토큰부터, 볼륨 4 GiB 여유 보장, LRU cap | disk 공간, read-back 느림 |
| `ple-row-cache` | 1048576 | 가져온 row의 bounded cache (row bytes). `0` = off. 테이블을 **읽는 방식**은 `ple-io`(기본 `direct`) — 아끼는 쪽이 기본이라 건드릴 필요 없음 | 미미함 |
| `shared-expert-arena` | off | resident arena를 하나의 MAP_SHARED 파일로 (프로세스 여러 개일 때 중복 제거) | 모델 여러 개일 때만 의미 |

`idle-sleep` / `idle-unload`는 유휴 후 VRAM을 놔주지만 **Linux 전용**입니다 ([running.md](../docs/running.md#sleep---idle-sleep)).
이 Windows build의 `bin/basalt.exe --help`에도 없습니다.

## 반대 방향으로 가는 것들 (함정)

- **`kv-resident`** — 카드를 아끼고 pinned RAM을 씁니다. RAM 레버가 아니라 카드 레버입니다.
- **`expert-cache`를 과도하게 낮추기** — expert가 RAM tier로 올라와서 RAM이 오히려 늘고 속도도 떨어집니다.
- **`resident-experts` off / `mmap-experts`** — RAM은 page cache로 돌아가지만, 다른 프로세스가 그 페이지를 먹으면
  expert를 매번 파일에서 다시 읽습니다.
- **`prompt-cache 0`** — 700 MB(6개 × 약 118 MB) 아끼려고 prefill을 통째로 다시 읽게 됩니다.
- **`k8v4`는 `kv-resident`와 함께 못 씁니다** (시작 거부).
- **`ple-io: ram`** — n-gram(PLE) 테이블을 mmap으로 띄우고 **시작할 때 통째로 RAM에 lock**합니다. 여기 기본값이 이미
  `direct`(4 KiB unbuffered 읽기, 테이블이 엔진 메모리·파일 캐시에 안 들어옴)라 Strata처럼 명시할 필요가 없습니다 — 아끼려고
  건드릴 게 아니라 `ram`으로 바꿀 때만 RAM이 ↑입니다. Windows에선 파일이 매핑되면 `direct`도 file cache를 경유합니다
  ([platforms.md:50](../docs/platforms.md), 표는 [diagnostics.md:59](../docs/configuration/diagnostics.md)).
- **`relaxed-drafting`, `route-tail-skip`, `route-prior`** — 출력만 바꾸고 VRAM/RAM은 거의 안 줄입니다.

## VRAM/RAM을 줄이지 않는 설정

`--no-capture`(및 함께 쓰는 `--stage-timing`)는 [진단용](../docs/configuration/diagnostics.md)이고 VRAM 절약 수단이 아닙니다.
`--spec`, `--mtp-max-t`, `--mtp-window`는 verify 윈도우와 drafter의 cell 윈도우 크기이며, footprint는 문서에 없으니
`/metrics`로 직접 재고 판단합니다. `--pool-workers`는 CPU입니다.

## 두 가지 시작점

카드가 부족한 기계 (영문 공식 low-VRAM 레시피 기준, [examples.md](../docs/configuration/examples.md)):

```json
{ "version": 2,
  "models": [{ "model": "model.basalt", "gpu": "0", "max-context": 65536, "kv": "q4_0" }],
  "engine": { "expert-cache": 3000, "vram-reserve-mib": 2000, "resident-experts": true } }
```

RAM이 부족한 기계 (카드는 기존 그대로, 출력은 원래 런과 완전히 동일):

```json
{ "version": 2,
  "models": [{ "model": "model.basalt", "gpu": "0", "max-context": 262144, "kv": "int8" }],
  "engine": { "resident-budget-gib": 40, "ram-reserve-mib": 8192,
              "prefill": "auto:8192", "prompt-cache": 2 } }
```

위 둘째 블록은 정확도를 건드리지 않습니다. `kv`를 `q4_0`/`k8v4`로 내리는 것만 출력을 바꿉니다.

## 바꾸고 나서 확인할 것

재시작이 필요합니다(서버 재시작 = 백엔드 재기동). 전후로 같은 필드를 비교합니다 — 카드: `expert_cache_mib`, `expert_slots`,
`vram_free_mib` / 호스트: `arena_mib`, `conversation_cache_*` — 그리고 디코드 속도도 한 번. 이 표의 모든 레버는 속도와
교환이기 때문입니다. 속도 재기: [community benchmarks](../docs/community.md), 콜 레이트는 `bin/basalt-probe`
([probe](../docs/probe.md)), 프리필 깊이 + 디코드 픽스처는 `bin/basalt-bench`
(`-p 16384 -t conv,struct,prose`, 픽스처는 `data/bench/`).
