# Qwen4-35B-A3B 서빙 분석 (2026-12-05)

대상 파일 `Qwen4-35B-A3B-KO-Gate-Q8_0.basalt` (61,802,759,899 B = 57.6 GiB)를
`D:\study\ai\adamant\models\`에 받아 서빙하는 문제. 소스 변경 없이 실측한 사실만으로 쓴다.

원문 근거: basalt `main` = `dd47fbf9`, adamant `main` = `f017f761`, 포크 지점 `d2480d12`.

<<<<<<< HEAD
출력 품질 문제의 원인과 수리는 [Qwen4 품질: 채팅 프로토콜 선언 결함](qwen4-35b-a3b-quality.md).

=======
>>>>>>> origin/main
## 결론

| 항목 | 판정 |
|---|---|
| 엔진 아치 | **공유** — Qwen4 팩의 아치 문자열은 `qwen4exp`. adamant의 어댑터·등록으로 성립 |
| 다모델 등록 심 | adamant에 `cmake/models.cmake` 없음(하드코딩 1모델). 아치가 같으니 **불필요** |
| 팩 생성(컨버터) | **차단** — adamant는 HF 아치 `"qwen4exp"`만 읽고, Qwen4는 `qwen4_moe`(dense는 `qwen4`) |
| 양자화 포맷 | 파일명이 **Q8_0** — NVFP4(Blackwell 전용) 차단과 무관할 수 있음. 팩 헤더 실측 전 미확정 |
| 비디오 입력 | **차단** — adamant에 `video` 플래그 0건. Qwen4는 text/image/video |
| 기본 드래프터 | **차단** — DFlash 2는 단일 카드 기본이고 투영이 NVFP4 기본(Blackwell) |
| Ada 실측 근거 | **0건** — basalt 문서·커뮤니티 런 전부 Blackwell(RTX 5090 400 W), `maxContext 1048576`, `maxGpus 1` |

엔진 무관로 바로 들어올 수 있는 것(5커밋, `src/` 미포함): `053c9b92`(컨버터 + MTP 드래프트 어휘),
`cc1a1876`(채팅 프로토콜), `cfa5a59a`·`8c34d5f6`(FP8 체크포인트 루트 문서·정밀도), `f2ef9d4f`(모델·정밀도 페이지).

엔진에 결합된 것(9커밋, `src/models/qwen4exp/**`·kernels·CMakeLists): `9c970028`(indexer rotary rotate),
`b22b2355`(QSA `idx_block`로 `disk_row_cells` 오버라이드), `554ddcc8`(GDN lazy commit),
`5fddcd97`(PLE `solo_bound_`), `22d2323f`(이미지 오프셋), `ed511041`(prefill pinned algorithm),
`08b705d5`·`a904ebd2`·`6fac3ccd`(DFlash 2 + wide-window hc8).
이들은 adamant의 `qwen4exp`가 basalt/main과 **265파일 +19,681/−15,019**로 갈린 위에 얹혀 있다.

## adamant에 있는 것 / 없는 것 (실측)

| 구성 | basalt `main` | adamant `main` |
|---|---|---|
| 모델 디렉터리 | `deepseek41 ernie55 gemma4 glm5next hy4flash inkling2 qwen35 qwen4exp` | `qwen4exp` 하나 |
| 등록 | `builtin.cpp`가 `builtin_models.inc` 생성물 순회 | `builtin.cpp`가 `qwen4exp` 하드코딩 |
| 컨버터 | `tools/convert/qwen4moe_spec.py` + 테스트 3 + testdata 2 | `tools/convert/arch/qwen4exp.py` (`"qwen4exp"` 키만) |
| HF 아치 키 | `qwen4`, `qwen4_exp`, `qwen4_exp_text`, `qwen4_moe`, `qwen4_moe_text`, `qwen4_text`, `qwen4exp` | `qwen4exp` |
| 채팅 프로토콜 | `serve/models/qwen4.py`, `qwen4_encoding.py`, `PROTOCOL_PRETOKENIZERS = {"qwen4": "qwen4"}` | `serve/models/qwen4exp.py` 하나 |
| 드래프트 어휘 | `data/draft-vocab/qwen4-mtp.txt` | 없음 |
| FP8/FP4 커널 | — | 없음(`docs/precision/ada.md`: "No kernel uses FP8 or FP4 tensor instructions") |
| NVFP4 로드 | 네이티브 FP4 tensor instructions | 정수 MMQ(전 크기). 롱 프롬프트에서 q8_1 라운딩 → 수치 차이 명시 |
| 비디오 | `--video-max-tokens`(기본 12,288 병합 토큰, 최대 262,144) | 플래그 없음 |

## Q8_0 파일이 바꾸는 것

이름의 `Q8_0`이 사실이면 위 표의 NVFP4 차단이 이 파일에는 걸리지 않는다. adamant는 정수 MMQ
경로로 비-네이티브 포맷을 받으므로, 아치 문자열이 `qwen4exp`이면 **컨버터 없이도 로드를 시도할 수
있는 케이스**다. 다음을 팩 헤더에서 실측해야 확정된다:

- 아치 문자열(`qwen4exp`인지)
- 양자화 포맷과 전문가 티어 구성(슬롯 크기)
- `max_context`, 토크나이저의 `chat_protocol` 키(`qwen4`면 서버 쪽 프로토콜 심 필요)
- 비디오 섹션 유무(있으면 로드 경로가 그걸 요구하는지)
- PLE / hyper-connection / QSA 레이어 존재 여부(adamant 어댑터가 다루는 범위인지)

## 서빙 시도 순서

1. 팩 헤더 실측(위 5항목). `qwen4exp`가 아니면 이 문서의 결론이 다시 열린다.
2. 서빙 설정 추가: `models/`에 모델 항목, `--kv int8`, `--kv-resident 0`, `--max-context`는
   팩 값보다 작게(4090 24 GB + RAM 티어 45 GiB 기준). `--vram-reserve-mib`는 걸지 않는다
   ([perf-bench-20261128](perf-bench-20261128.md)에서 디코딩 −19% 실측).
3. 전문가 슬롯 크기와 개수를 `/metrics`에서 확인하고, 히트율로 디코딩을 판정한다
   (엘라스틱 KV 플로어 32,768셀 = 16,384토큰, 그 위 토큰 68개마다 슬롯 1개 밀려남).
4. 채팅 프로토콜이 `qwen4`면 `serve/models/qwen4*.py`를 포팅해야 대화가 정상 렌더된다
   (Jinja 템플릿 없이 모델 자체 인코더 `encoding_qwen4.py` 사용).
5. 품질 게이트: `basalt-bench --quality` PPL/KLD를 BF16 기준 대비 돌린다. 포맷이 네이티브
   경로가 아니면 수치가 upstream과 다르다.
6. 헤드라인 수치는 maintainer 런으로만. 이 문서에 Ada 성능 숫자를 넣지 않는다(근거 0건).

## 다운로드 실측 (운영 메모)

- `curl -C -` 재개는 HF Xet CDN에서 실패한다(Range 미광고 → 즉시 종료, 로그도 안 남김).
- ssh로 띄운 분리 프로세스(`Start-Process`)는 세션 종료와 함께 죽는다. 세션을 유지해 포그라운드로
  받아야 한다.
- `hf download <repo> <file> --local-dir <dir>`가 옳다(청크 병렬·재개·체크섬). 같은 파일을
  두 프로세스가 받으면 `.cache\huggingface\download\<file>.lock`에서 하나가 대기한다.
- 실측 속도 curl 단일 연결 49 MB/s → 57.5 GB 약 20분. D: 여유 488 GB.

## 팩 실측 (컨테이너 헤더, 2026-12-05)

`Qwen4-35B-A3B-KO-Gate-Q8_0.basalt` = `BASALTMF` version 2, 16섹션, `file_bytes` 61,802,759,899
(HF 크기와 일치 → 엔진의 잘림 검사 통과). 포맷 정의: `include/basalt/core/model_format.hpp`,
`docs/model-file.md`. `meta`는 **파일 끝**(offset 61,794,680,832, 8,079,067 B)에 있어서
다운로드가 끝나야 `gguf_kv`를 읽을 수 있다.

| 섹션 | 바이트 | 서빙 관점 |
|---|---|---|
| `experts` | 34,225,520,640 | 라우트 전문가 블롭. page-locked RAM 상주 규모 |
| `gguf` | 25,144,217,600 | 비-전문가 텐서 |
| `dense` / `dense.index` | 809,652,736 / 77,042 | 밀집 가중치 풀 |
| `vision/mmproj` | 902,821,664 | **비전 프로젝터 있음** → `--vision` |
| `vision/text_vocab` | 10,935,616 | 비전 어휘 |
| `hc8` | 377,236,736 | 하이퍼커넥트 8비트 사본 — **필수 섹션**, 존재 확인됨 |
| `mtp/dense` `mtp/experts` `mtp/dense.index` | 69,106,688 / 226,492,416 / 1,831 | 드래프터(MTP) 내장 → adamant의 `--mtp` 경로 |
| `mtp/draft_vocab` | **없음** | basalt는 Qwen4 팩에 넣는 쪽으로 갔다(`053c9b92`). 이 팩은 없음 |
| `tokenizer/*` | merges 3.4 MB, vocab 5.7 MB, **tokenizer.json 530 B** | 530바이트는 스텁 — `qwen4` 프로토콜 경로 가능성 |
| `meta` | 8,079,067 @ 파일 끝 | 아치·양자화·컨텍스트·`chat_protocol` — 완료 후 |

`resident-experts`는 config·커맨드라인에 없어도 `--expert-profile`이 있으면 자동 ON이고
(`cli/options.cpp:43-44`, 4개 플래그 묶음 `flags.cpp:166-167`) 지금도 ON이다
(로그 `resident RAM: 44.01 GiB of experts in RAM`). 34.2 GB experts는 96 GiB RAM에
page-locked로 들어간다. 단 지금 서버가 44 GiB를 상주시키므로 **두 모델 동시 서빙은 안 되고**
서버를 옮겨야 한다.

## 엔진 9커밋의 main twin 판정 (실측)

`git log main --grep=<subject>`로 twin을 찾았다: **9건 전부 없음.**

| 커밋 | 성격 | Qwen4에 필요한가 |
|---|---|---|
| `9c970028` indexer commit rotary rotate | QSA 인덱서 정확성 | 지오메트리 조건부(meta 확인 필요) |
| `b22b2355` `disk_row_cells()` + QSA `idx_block` | QSA 스트리밍 지오메트리 | 조건부 |
| `554ddcc8` `--profile`에서 lazy GDN commit 끔 | 프로파일 모드 정확성 | 조건부 |
| `5fddcd97` `zero_slot`에서 `solo_bound_` PLE 창 정리 | 대화 캐시 시 PLE 상태 | 조건부 |
| `22d2323f` verify 창에서 이미지 오프셋 1회만 | 비전 + verify | 비전 쓰면 필요 |
| `ed511041` dense 프롬프트 곱 형태별 pinned algorithm | 프리필 결정성(청크 폭 무관) | 품질 게이트 전 채택 권장 |
| `08b705d5` `a904ebd2` DFlash 2 기본 + NVFP4 투영 | Blackwell 전용 드래프터 | **불필요**(MTP 사용) |
| `6fac3ccd` wide-window hc8 한 쌍 런치 | 성능 | 불필요 |

## 채팅 프로토콜 포팅 완료 (2026-12-05)

팩의 `tokenizer/tokenizer.json`(530 B)이 `"pre": "qwen4"`를 담고 있어서(분할 정규식은 `LLAMA_VOCAB_PRE_TYPE_QWEN35`,
팩에 내장) 메타 없이 프로토콜을 확정하고 포팅했다.

| 파일 | 내용 |
|---|---|
| `serve/models/qwen4_encoding.py` | Qwen의 `encoding_qwen4.py`를 그대로 벤더링(622줄, stdlib만 사용). 라이선스 항목 추가 |
| `serve/models/qwen.py` | `qwen4exp.py`/`Qwen4Exp` → basalt 이름으로 (`qwen.py`/`Qwen`) |
| `serve/models/qwen4.py` | `Qwen4(Qwen)`, `Qwen4Template`, `Qwen4Parser`, `QWEN4_PROTOCOL`, `is_qwen4_template` |
| `serve/models/__init__.py` | `CHAT_PROTOCOL_KEY`, `PROTOCOL_PRETOKENIZERS`, `chat_protocol(kv)`, `dialect_for(arch, template, protocol)`, Dialect의 새 필드 `reasoning_wrap_up`·`strict_literals`·`template_kwargs` |
| `serve/frontend.py` | `OutputParser.trim_newlines`(Qwen4는 `False`), `mark_think_literals(..., strict)`, `preserve_kwargs`, thinking 컨트롤(`chat_template_kwargs.thinking`이 `enable_thinking`을 이김, `reasoning.enabled`) |
| `serve/service.py` | `render_prompt`가 `dialect.template_kwargs`를 적용, 예산 도달 시 `reasoning_wrap_up` |
| `serve/engine/modelfile.py`, `serve/server.py` | `cfg["chat_protocol"]` → 템플릿과 함께 `dialect_for` |
| `tools/tokenizer.py` | `IGNORE_MERGES = {"qwen4"}` + 어휘 항목 조각을 통째 토큰으로 내는 경로 |
| `serve/tests/test_qwen4_dialect.py`, `test_qwen4_encoder.py`, `fixtures/qwen4_golden.json`, `tools/qwen4_golden.py` | basalt에서 이식한 골든 테스트(38건) |

테스트: `serve/tests/test_qwen4_{dialect,encoder}.py` 38건 OK(4건은 `BASALT_QWEN4_TEMPLATE` 게이트),
`tools/test_tokenizer.py` + modelfile/quoted/tool 계열 73건 OK.

**adamant에 없는 것 때문에 골든에서 뺀 케이스**: 비디오(비디오 경로 없음), `reasoning_budget` 필드(adamant는
`reasoning_budget_tokens`). **미포팅 수정**: basalt `#1306`(````</think>```로 닫히는 펜스가 답변을 계속 붙드는 것) —
adamant는 `</think>`에서 펜스 상태를 지운다. 그 케이스는 테스트에서 빠졌다.

## 팩 실측 2차: meta (다운로드 완료, 2026-12-05)

`st_size` 61,802,759,899 = 헤더 `file_bytes` 일치. `gguf_kv` 60키, 텐서 902개.

| 항목 | 실측 |
|---|---|
| `general.architecture` | **`qwen4exp`** → adamant 엔진·방언 모두 대응 |
| `tokenizer.ggml.pre` | **`qwen4`**, `tokenizer.chat_protocol` 키 **없음** → `chat_protocol()`의 pre-tokenizer 폴백이 발동해서 **Qwen4 방언 선택** |
| `general.file_type` / `quantization_version` | 7 (Q8_0) / 2 |
| experts | `q8_0` (ggml reference, 32값/블록, gate·up·down), **256개/레이어**, 40레이어, **블롭 3,342,336 B (3.19 MiB)**, 합 34,225,520,640 |
| dense | 투영 Q8_0, `per_layer_token_embd.weight` BF16/F32→Q8_0 |
| `qwen4exp.context_length` | **1,048,576** |
| 전문가 사용 수 | 8 (top-8), `expert_feed_forward_length` 512 |
| 샘플링 기본값 | temp 1.0, top_k 20, top_p 0.95 |
| mtp | `expert_format` **q2_0**, `draft_vocab` **false** → adamant는 선택 섹션이라 정상(`decode/mtp/head.cpp:18`의 `exists()` 가드) |
| vision | `qwen3vl_merger` 프로젝터 902,821,664 B + `vision/text_vocab`, `general.tags` = image-text-to-text |
| 기타 | PLE(ngram 3, heads 16), hyper_connection(4, low_rank 256), QSA indexer top_k 2048, GDN 40레이어 중 부분, mrope interleaved |
| 변환 | `korean_context_head_edit`: `lm_head.weight` rank_one, bias −4 ("KO-Gate") |

서빙 수치: 전문가 34.2 GB는 page-locked RAM 상주(`resident-experts`는 profile 때문에 자동 ON). VRAM 티어 슬롯 수는
`예산 / 3.19 MiB` — 지금 모델의 1.945 MiB보다 블롭이 1.64배 커서 같은 예산에서 슬롯이 39% 줄어든다.
`--max-context`는 팩이 1,048,576을 선언하므로 명시 선택이 필요하다(KV는 지금 모델과 포맷이 같다).

## 모델 헤더 없이 지금 할 수 있는 것

1. ~~**채팅 프로토콜 포팅**~~ — **완료** (위 표).
2. **서빙 설정 초안** — 모델 항목, `kv: int8`, `kv-resident: 0`, `vision: dynamic`,
   `expert-profile`(이 모델 전용 새 프로필), 대화 캐시. 채울 칸은 `max-context`(팩 값)와 전문가 지오메트리.
   `vram-reserve-mib`는 걸지 않는다([perf-bench-20261128](perf-bench-20261128.md) 디코딩 −19%).
3. **메모리 예산 확정** — 34.2 GB page-locked + KV + 서버 이전 계획(현 서버 44 GiB 상주).
4. **품질 게이트 커맨드 준비** — `basalt-bench --quality` 형태(`docs/precision/quality.md:50,58`).
5. **컨버터 아치 키(`qwen4_moe` 등 7개)는 안 해도 된다** — 팩을 만드는 작업이라 받은 팩을 쓰는 데 불필요.
6. **비디오는 보류** — adamant 포크(`d2480d12` = `v0.3.2-7`, 2026-11-08)가 video 도입
   (엔진 `40e1e2b6` 등 2026-11-12, 릴리스 0.3.3)보다 **이전**이다. `git log -S video_marker`가
   adamant 이력에서 0건 — 이 트리에 그 코드가 한 번도 없었다. `docs/models/qwen38-flash-next.md`의
   "No video"(커밋 `660d224d`, 2026-11-05)는 제거 선언이 아니라 그 시점에 없던 기능에 대한 범위 서술이다.
   즉 **금지된 것이 아니라 미포팅 항목**이고, NVDEC는 Ada에 있고 Blackwell 전용 금지 조항에도 걸리지 않는다.
   텍스트+이미지는 이 팩으로 성립하므로 Qwen4 서버가 뜬 뒤 판단할 일.

## 기하학 포팅 1단계 완료 (2026-12-05)

| 파일 | 내용 |
|---|---|
| `include/basalt/models/qwen4exp/shape.hpp` (신규 48줄) | 내장 shape 3개와 active shape 인덱스. `kFlash{2560,24,48,128,640,320}`, `kMoe{2048,16,32,256,512,320}`, `kA3b{2048,16,32,128,512,256}` |
| `src/models/qwen4exp/meta.hpp` | `geometry_from_meta`(팩의 폭·라우터/GDN 게이트·PLE를 읽고 커널이 안 만들어진 폭은 키와 값으로 거부), `shape_of`, `select_shape` |
| `decode/layout.hpp` | `idx_top_k idx_block n_rot n_expert_used norm_topk gdn_gate_silu ple_layer ple_dim ple_eos dense() ffn_width()` — 기본값은 전부 Flash-Next의 것 |
| `load/qfn_run.cpp` | 로드 때 팩 meta에서 `g0`를 만들고 shape를 고른다 |
| `tests/models/qwen4exp/meta_test.cpp` + CMake | 호스트 전용(모델·CUDA·팩 파일 없음), `basalt_cpu_test` |

검증: macOS `clang++ -std=c++20`로 컴파일·실행 → 체크 34개 전부 통과(`all passed`). 커널과 수치 경로는 건드리지 않았으니 확정 게이트는 그리디 동일성 검사다(사용자 실행).

팩 실측과 대조: 이 팩의 폭은 2048 / 16 / 32 / 128 / 512 / 256 = **kA3b 그 자체**. expert 256, top-k 8, PLE layer 1 rows 128, `compress_ratios` 첫 비 zero 4, gate `sigmoid`, `expert_weights_norm` True, `key_length` 256, `interval` 4, `state_size` 128, `group_count` 16, `conv_kernel` 4, `rope` 64 → `geometry_from_meta` 통과.

안전장치: 커널이 shape별 인스턴스화를 갖기 전에는 flash가 아닌 shape를 **할당 전에** 거부한다(`shape (...) is not compiled in, the kernels are built for Flash-Next's (...)`). a3b 팩은 이제 자기 폭을 이름으로 밝히고 멈춘다 — 2560용 커널로 2048 데이터를 달리는 메모리 침범이 안 난다.

남은 것(3단계): 커널을 shape별 TU로 분리(`native_ple_postops_body.inc` + per-shape `.cu`)하고 헤더 constexpr 폭을 active shape로 바꾼다. 업스트림 `9a084cc5`가 그 형태(13개 커널 파일·헤더).

커밋: `e47c209d`(C++ 기하학), `0b1ac4f5`(채팅 프로토콜).

## PLE 2048 포팅 완료 (2026-12-05)

팩 메타 실측: `general.architecture = qwen4exp`, hidden 2048, `qwen4exp.embedding_length_per_layer_input = 128`
(= 2048/16), `qwen4exp.ple.layers = [1]`, 전문가 FF 512. 즉 PLE는 이 팩에 있고 16행 × 128 = 2048 벡터다.

시도 결과 엔진이 시작에서 막았다. `src/models/qwen4exp/load/qfn_run.cpp:244`가 `shape_is_flash()`가
아닌 팩을 "(2048, 16, 32, 128, 512, 256) is not compiled in"으로 거부한다. 이 게이트는 adamant 쪽
코드이고 basalt `main`에는 없다. 원인은 실제 커널 쪽에 있다 — adamant의 PLE 커널·테이블은
2560/160을 컴파일 상수로 쓰고 있었다.

basalt `9a084cc5`(per-layer embeddings at a 2048 hidden size, 22파일 +499/−434)를 포팅했다.

| 커밋 | 내용 |
|---|---|
| `8dff8c11` | `native_ple_postops.cu`의 커널 본문을 `native_ple_postops_body.inc`로 옮기고 숨은 크기별로 두 번 인스턴스화(2560·2048). `.cu`는 디스패치만 남고, `kShapes`에 사본 없는 폭이 늘면 `static_assert`가 빌드를 막는다 |
| `666d48ed` | n-gram 테이블의 행 폭을 팩에서 받는다(GGUF `ne0`, 32의 배수·최대 160). `PleTable::head_dim()`이 그 폭을 알리고 gather는 16행 × 그 폭을 쓴다. 로드에서 행 폭이 히든 크기가 아니면 거부 |
| `21bd97e3` | PLE 블록의 폭(`n_embd`, 하이퍼커넥트 4·`n_embd`)을 액티브 셰이프에서 받는다. 히스토리 전진은 폭을 커널 인자로 받고 스크래치·세션 레이아웃이 같은 값을 따른다 |

`meta.hpp`의 폭 게이트(`ple_dim * 16 == n_embd`, 2560·2048)와 `meta_test.cpp`의 핀은 이미 있어서
그 부분은 그대로 뒀다. 테스트는 기본 셰이프(Flash-Next)에서 도므로 `NG_N_EMBD`·`PLE_HEAD_DIM`
상수를 계속 쓴다 — 액티브 셰이프 기본값이 2560이라 런타임 값과 일치한다.

### 남은 것 (2048 팩을 띄우려면)

basalt의 커밋 단위 그대로. 폭이 다른 커널 가족은 아직 adamant가 단수 인스턴스다.

| basalt 커밋 | 대상 | 크기 | 상태 |
|---|---|---|---|
| `9a0d6dc9` | QSA 어텐션·인덱서·gate/residual 6종을 양쪽 폭으로(`*_body.inc` 6개 + `qsa_select_wide.cu`) | 17파일 +4155/−3820 | 완료 `6967fd4d` |
| `ca1c1dfa` | 드래프터 전문가를 2048/512로(`s2_expert_grouped_body.inc`) | 6파일 +990/−922 | 완료 `0f690afe` |
| `14ce5c12` | fused 하이퍼커넥트 리드를 2048로(`hc_fused_a3b.cu`) | 8파일 +71/−14 | 완료 `4ee544fd` |
| `53535088` | Qwen4 비전 프로세서(`vision_geometry.hpp`) | 8파일 +70/−9 | 완료 `21bd97e3` |

게이트(`qfn_run.cpp`)는 `dbf0b75a`에서 열렸다. 2048 폭을 받고, 캐리어에 없는 폭은 배정 전에 거부한다.

### 2048 라운드 완료 (2026-12-05)

다섯 유닛이 main에 있다. `21bd97e3`(비전) → `4ee544fd`(hc_fused 2048) → `0f690afe`(드래프터 전문가 2048/512)
→ `6967fd4d`(QSA 6종 양쪽 폭) → `dbf0b75a`(게이트). 그 뒤 분할을 고친 커밋 세 개와 테스트 픽스스처 두 개.

- QSA 분할은 adamant 서명으로 forwarder를 만든다. upstream의 thin `.cu`는 시그니처가 달라서 그대로 쓰면 링크가 안 붙는다.
  body가 자기 entry point를 부르는 자리(scratch 크기, variant probe)는 자기 사본을 가리켜야 하므로 각 namespace에 선언을 먼저 둔다.
- `q4_wide()`는 `inline`: TU마다 정의되면 LNK2005.
- registry 픽스스처의 `expert_used_count`는 12였다. 기하학 포팅(`e47c209d`)이 1..10으로 묶었으므로 8로 옮겼다.

### 검증 상태

- 빌드: Windows(`D:\study\ai\adamant-a3b2` 워크트리, VS 2022·cuda 13.3·sm_89) `basalt` 타깃.
  `D:\study\ai\adamant\bin\basalt.a3b.exe` md5 `86c34c0a7dc204c9ad356bc9be39c86f` (c9f10401). **실행하지 않았다.**
- CPU 라벨 스위트: 73개 전부 통과 (`ctest -L cpu`, GPU 불필요). 커널 분할이 2560 경로를 건드리지 않았다는 1차 근거.
- 그리디 A/B(2560 경로 수치 불변)는 `ab-*.bat`으로, 2048 서빙 실측은 서버를 띄워야 한다. 둘 다 운영 서버를 내려야 하는 작업.

### 캐리어에 없어서 못 가져간 것

- kMoe(2048)의 256-폭 indexer scorer: adamant의 indexer는 128폭 사본만 있다. 2048 팩의 indexer 폭이 256이면 게이트가 배정 전에 거부한다.
- fp4 KV, video 경로: adamant에 해당 모드/입력이 없다.

<<<<<<< HEAD
## 붕괴의 원인: PLE 해시 상수 (2026-12-06)

증상은 생성 시작 후 토큰 반복(`thinking repeated one token 256 times`, `!` 더미)이고 spec 0/8·그리디 모두 동일했다.

| | 팩(Qwen4-35B-A3B) | 엔진이 쓰던 값(Flash-Next) |
|---|---|---|
| PLE 표 | `per_layer_token_embd.weight` Q8_0 `[128, 160003584]` | `PLE_TABLE_ROWS = 320001536` |
| `head_vocab_sizes` 합 | 160,003,086 (헤드당 약 1000만) | 320,001,536 (헤드당 약 2000만) |
| `head_offsets` 최대 | 150,002,747 | 300,001,275 |
| `layer_multipliers` | `[23703573157769, 20109073645365, 8052911324071]` | 동일 |

행 인덱스는 `offset[h] + hash % vocab[h]`다. 엔진은 `ple_artifact_consts()`의 Flash-Next 값으로 1.6억 행 표를 인덱스해
표 밖·엉뚱한 행을 읽었고, 그 값이 layer 1에 더해진다(`ple.layers = [1]`). dense 경로는 멀쩡하니 문장은 시작하고 PLE가 개입하면서 무너진다.
PLE 표 파일은 필요 없다 — 표는 팩 안의 텐서이고, `--ple-gguf`가 없으면 엔진이 모델 파일에서 연다.

Swift(Flash-Next) 팩 실측: `head_offsets`가 하드코딩본과 완전 동일, 표 320,001,536행 ≥ 합 320,001,446.
그래서 메타데이터에서 읽어도 Swift는 같은 값을 받고 **비트 동일**이다.

고친 것: `PleTable::read_consts`가 팩 메타데이터에서 `layer_multipliers`·`head_vocab_sizes`·`head_offsets`를 읽고,
오프셋이 어휘 크기의 running sum인지, 표 행 수가 그 합 이상인지 검사한다. 어긋나면 서빙을 거부한다(조용한 붕괴 대신 원인 문구).
로더(`src/models/qwen4exp/load/vision.cpp`)가 그 값을 쓰고 `ple_artifact_consts()`는 parity 테스트의 참조로만 남는다.
테스트: `ple_reader_test --selftest`의 `read_consts_check` — 자체 값 복원, 표 1행 부족 거부, running sum 아닌 오프셋 거부, 메타데이터 없음 거부.

## 관련 문서

- [perf-bench-20261128](perf-bench-20261128.md) — 리저브·컨텍스트 A/B와 엘라스틱 KV 기전
=======
## 관련 문서

>>>>>>> origin/main
- [perf-priorities-20261123](perf-priorities-20261123.md) — 19항목 우선순위와 채택/거부 판정
- [upstream-porting-plan](upstream-porting-plan.md) · [upstream-triage-20261123](upstream-triage-20261123.md)
- basalt 쪽 원문: `docs/models/qwen4-35b-a3b.md`, `docs/models/qwen4-moe.md`,
  `docs/precision/qwen4-35b-a3b.md`

## 서빙 시도로 드러난 게이트 (2026-12-05)

`bin\basalt.a3b.exe serve --config qwen4-35b-a3b-q8.config`를 순서대로 올리며 막힌 지점과 그 원인.
로그의 `(... MiB of ... MiB VRAM free on this GPU)`는 요청량이 아니라 남은/전체 VRAM 문구다.

| 순서 | 막힌 문구 | 원인 | 처리 |
|---|---|---|---|
| 1 | `native embedding: token_embd.weight is absent, of another shape, ...` | `model.cpp`가 임베드에 **기본 생성 기하학**(2560)의 폭을 넘겼다. 팩은 2048 | 팩 meta로 `g`를 채운다. 같은 `g`가 expert profile 키(`n_layers`,`n_expert`)와 `context.g`에도 들어간다 — `b5e3116c` |
| 2 | (서빙 전 정적 발견) A3B 팩이 kMoe 사본으로 배정됨 | `fused_gr`는 전문가 폭과 hc low-rank를 상수로 삼는다. kA3b는 (512, 256)로 kFlash(640,320)·kMoe(512,320)과 모두 다르다 | `q4_a3b` 사본과 3방향 switch, 공유 사본 5개 파일에 폭을 박는 `static_assert` — `a0d15827`, `774682f9` |
| 3 | `mtp: ... is missing or shorter than the draft layer's experts` | 드래프터에 **정규 기하학 기본값**(512 전문가, 2560/640)을 넘겨 기대 크기가 675 MiB, 팩의 mtp experts 섹션은 216 MiB | upstream의 `MtpDrafter::draft_geometry`(폭은 모델 것, 드래프터 전문가 수는 섹션 크기 ÷ blob 크기) — `16fc4ab6` |
| 4 | `prefill: geometry differs from the artifact's` | prompt 커널이 2560을 컴파일 상수로 가진다 | `common.hpp`의 폭을 런타임 `g_dims`로(upstream의 `Dims`/`sync_dims`), 두 파일(`kernels.cu`, `gdn_chunked.cu`)을 shape별 사본 + dispatch로 — `031b1f26`, `d995536c`, `fc86b71a` |

4까지 지나면 로딩은 성공한다: `loaded 34.5GiB 48.1s cuda0=2.6GiB ram=31.9GiB`, `kv 0.5/3.3GiB cuda0 elastic`.
prefill **실행** 자체는 아직 검증되지 않았다.

### shape 분할 규칙

- 폭을 컴파일 상수로 쓰는 파일만 사본을 늘린다. `kernels_body.inc`·`gdn_chunked_body.inc`는 `Q4_NS`/`Q4_SHAPE`를 정의해 3번 포함하고,
  entry point는 `shape_index()` switch로 active 사본에 간다. Flash-Next 사본은 예전 코드 그대로다.
- host 쪽 크기 계산은 런타임 폭(`sync_dims`를 `init`·`bytes_needed`·`layout_fits`에서 부른다).
- 상수로 남는 것: head 폭 256, GDN key head 16, GDN head 폭 128, `HC = 4`. shape.hpp가 `value() == heads * 256`을 static_assert로 묶는다.
- `moe_fused.cu`·`moe_fused_iq.cu`는 Q2_0/i-quant 팩의 blob layout(2560/1280/640)을 하드코딩한다. 이 팩은 Q8_0이라 그 경로를 타지
  않고, upstream도 동일하게 하드코딩한다 — 지원 경계의 위치가 두 트리에서 같다.

### 검증 상태

- 빌드: `D:\study\ai\adamant\bin\basalt.a3b.exe` md5 `8ae8c3411f72d173834fd079582f8ef8` (`fc86b71a`). **실행하지 않았다.**
- CPU 라벨 스위트 73/73 (`ctest -L cpu`).
- 2560 경로 수치 불변 확인: `D:\study\ai\adamant-exp\ab-prefill.bat` (greedy A/B, `basalt.exe` vs `basalt.a3b.exe`, IQ3_XXS 팩).
  서빙을 내린 뒤 실행. dry-run은 precondition 통과 확인.
