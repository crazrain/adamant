# Qwen4-35B-A3B 품질: 채팅 프로토콜 선언 결함

관련: [서빙 설정](qwen4-35b-a3b-serving.md) · 업스트림 문서 `basalt/docs/models/qwen4-35b-a3b.md`

## 증상

`Qwen4-35B-A3B-KO-Gate-Q8_0.basalt`를 서빙하면 출력이 무너졌다.

- `!!!!…` 문자 더미가 끝없이 반복, 세션을 꺼야 끝났다.
- 추론 블록이 시스템 프롬프트(AGENTS.md) 문구를 그대로 되울렸다.
- 추론이 "사용자가 안녕이라고 썼다. 잠깐, 사용자 메시지는…" 같은 자기 서술에 갇혔다.
- 입력을 "깨진 텍스트/인코딩 문제"로 취급하며 geometry 숫자(`2048,16,8192,262144,…`)를 토큰으로 뱉었다.
- 한국어 채팅이 특히 망가졌다.

## 원인

팩의 `meta.gguf_kv`에 `tokenizer.chat_protocol` 키가 **없다**. 서버는 그 키로 다이얼렉트를 고른다.

```
serve/engine/modelfile.py:111   "chat_protocol": chat_protocol(meta.get("gguf_kv") or {})
serve/server.py:244             dialect = dialect_for(cfg.get("arch"), template, cfg.get("chat_protocol"))
serve/models/__init__.py:66     protocol != "qwen4"이고 template도 qwen4가 아니면 -> Qwen()   # 호환 Jinja 경로
```

선언이 없으면 `dialect_for(None, None, None)`은 **`Qwen()`**을 준다. 즉 Qwen4 전용 인코더
(`serve/models/qwen4_encoding.py`, 업스트림과 md5 동일)를 거치지 않고 호환 템플릿으로 렌더했다.
업스트림 팩은 `tokenizer.chat_protocol = qwen4`를 선언하고, 그 경우에만 `Qwen4Template`이 인코더로 렌더한다.

엔진 커널·스펙·양자화 문제가 아니라 **프롬프트 규약** 문제였다.

## 수정

팩 메타에 선언을 넣었다. 코드·빌드 변경 없음.

```
python .tmp/set_protocol.py <pack> <repo> --set qwen4
```

저장소 자체 도구 `tools/model_file.py:append_section`을 쓴다(선언 섹션 추가 + 메타 교체, 메타 해시 검증,
되돌리기 디렉토리 생성). 되돌리기:

```
python .tmp/set_protocol.py <pack> <repo> --undo <pack>.undo-<stamp>
```

팩 크기가 새 메타만큼(약 8 MB) 늘고 옛 메타 영역은 0으로 채워진다.

## 검증

`check_dialect.py`(서버의 실제 config 경로를 GPU 없이 타는 확인)로 선택을 확인했다.

| | `chat_protocol` | 선택된 다이얼렉트 | 렌더러 |
|---|---|---|---|
| 수정 전 | 없음(None) | `Qwen` | 호환 Jinja |
| 수정 후 | `qwen4` | `Qwen4` | `Qwen4Template` = qwen4 encoder |

렌더 문자열(수정 후, `dump_prompt.py`):

```
<|im_start|>system
Reasoning effort is set to high.<|im_end|>
<|im_start|>user
안녕<|im_end|>
<|im_start|>assistant
<think>
```

A/B(`q4ab-full.bat`, `basalt.a3btail.exe` md5 `668f71255b64fb107f85c7e3af372d47`, tail gate 켜짐):

| 케이스 | spec 0 | spec 8 |
|---|---|---|
| ko-greet | content 비어 있음, 추론이 `The user wrote "안녕"` x4 루프 | finish=stop, content 13자, 추론 정상 |
| en-math | finish=stop, content 31자 | finish=stop, content 17자 |
| agent-ko | finish=stop, content 407자 | finish=stop, content 117자 |
| agent-ko2 | finish=stop, content 77자 | finish=stop, content 84자, 추론에 시스템 프롬프트 파편 x6 |

`!!!` 붕괴와 37배 반복은 **사라졌다**. 네 케이스가 전부 `finish=stop`으로 끝난다.

## 남은 품질 문제의 위치: 서빙 스택

팩은 정상이다(다른 환경에서 문제없이 쓰인다는 확인, 2026-12-06). 업스트림 문서·커뮤니티 런의 Qwen4는
공식 BF16 변환본과 RadixArk NVFP4이고, 4090에서 이 팩을 돌리는 경로는 이 포크뿐이다
(업스트림 메인 커널은 sm_120 전용, sm_89는 `PEER_ADA` 피어 티어뿐). 따라서 남은 저하는 서빙 스택 쪽이다.

업스트림 Qwen4 경로에서 우리와 다른 것(작은 파일은 전부 diff로 확인):

| 것 | 우리 | 업스트림 | 소비 지점 |
|---|---|---|---|
| `grammar_bans_thinking` | 없음 | `Qwen`이 True | `service.py:1621` 1곳 — thinking off 요청의 문법을 잠근다 |
| `thinks_in_blocks` | 없음 | True 계열 | `service.py` 11곳(디코드 루프 1600~2140행) |
| `reasoning_ban` | 없음 | 있음 | 3곳 — 강제 클로즈 후 thinking 재진입을 logit_bias로 금지 |
| `answer_lead` | 없음 | 있음 | 4곳 — 클로즈 뒤 답변 블록을 열어준다 |
| `caps` | 없음 | 있음 | 능력 표기 |
| `call_in_reasoning` | 없음 | `Qwen4Parser`가 False | 파서 |

`serve/models/qwen4_encoding.py`는 **업스트림과 md5 동일**이다. 차이는 인코더가 아니라 그 위의
디코드 루프다. 우리 `service.py`는 1,460줄이고 업스트림은 2,635줄이며, 우리 `serve/`는 포크 이후
자체 변경 8,660줄(web 모니터·telemetry·테스트)이 있어 통째 교체는 성립하지 않는다.

## 엔진 쪽 의심: 드래프팅 그리디 동일성 위반

업스트림 불변식(`docs/models/qwen4-35b-a3b.md`): **"Greedy output is bitwise the same with drafting on or off."**
실측에서 같은 프롬프트·`--greedy`로 `--spec 2`와 `--spec 8`이 **토큰 2에서 갈렸다**. 불변식이 깨진 것이고,
그건 qwen4exp MTP 경로의 결함 신호다. 우리 팩은 `mtp.draft_vocab: False`라 드래프트가 248,320행 전체 헤더를
스코어한다(업스트림 문서: 드래프트 어휘가 없으면 느리다).

검사: `ab-a3b-spec.bat basalt.a3btail.exe` (arms spec0 / spec8 / spec2 / cpu2, `--greedy`, 동일성 판정).
서빙을 내린 뒤에만 돌린다(런당 34.5 GiB 로딩).

## 결론

1. `chat_protocol = qwen4` 선언은 **영구 유지**. 이게 이 팩의 진짜 프로토콜이다. 붕괴(`!!!`, 37배 반복)가 사라졌다.
2. 프로토콜 고정 후 측정에선 **spec 8**이 우세(전 케이스 stop + content). spec 0 운영 판단은 깨진 프로토콜에서 나온 것이므로 무효.
3. 남은 저하의 용의자는 두 개이고, 둘 다 검사 준비가 끝났다:
   - 서빙: `grammar`이 Qwen4의 `<think>` 블록과 부딪히는가 → `q4ab-full.bat -Pairs tail-spec8,tail-spec8-nog,tail-spec0-nog`
   - 엔진: 드래프팅 그리디 동일성 위반 → `ab-a3b-spec.bat basalt.a3btail.exe`
4. 동봉 프로파일(`data/profiles/qwen4exp-40x256.prof`)과 우리 프로파일의 md5 차이는 결함이 아니다.
   업스트림 문서가 "그 프로파일은 RTX 5060 Ti에서 학습됐다"고 명시한다 — 카드별 학습물이다.
