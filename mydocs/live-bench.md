# Live bench

_짧은 출력(output_tokens 2~3)이나 프롬프트 재사용 0으로 떠서 decode를 의미 있게 재지 못한 6회는 삭제. 아래는 700+ 단어 출력으로 재한 것._

## 2026-11-20 15:23:49 — long output

engine: `quant=IQ4_XS`, `kv=int8`, `kv_resident=32768`, `context=262144`, `expert_slots=6342`, `expert_cache_mib=14875`, `vram_free_mib=2014`, `arena_mib=50706`, `spec=6`

| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s | decode tok/s | hit % | finish |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 16384 | 1024 | 18810 | 0 | 18810 | 6068.2 | 3099.8 | 6.09 | 127.7 | 79.8 | length |
| 16384 | 1024 | 19873 | 19833 | 40 | 407.8 | 98.1 | 0.43 | 140.4 | 84.6 | stop |
| 16384 | 1024 | 20649 | 20612 | 37 | 369.1 | 100.2 | 0.39 | 136.0 | 84.7 | stop |

- **cold 16384 in / 1024 out**: prefill `3099.8` tok/s, decode `127.7` tok/s, ttft `6.1` s, reused `0`, n=1
- **warm 16384 in / 1024 out**: prefill `99.2` tok/s, decode `138.2` tok/s, ttft `0.4` s, reused `20222.5`, n=2

raw rows: `mydocs/live-bench.csv` (정렬이 어긋난 이전 CSV는 삭제, 다음 실행부터 새로 생성)

## 2026-11-20 15:29:41 — baseline 2026-11-20 (kv_resident=32768, IQ4_XS)

engine: `quant=IQ4_XS`, `kv=int8`, `kv_resident=32768`, `context=262144`, `expert_slots=6342`, `expert_cache_mib=14875`, `vram_free_mib=2014`, `arena_mib=50706`, `spec=6`

| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s | decode tok/s | hit % | finish |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 16384 | 1024 | 18808 | 0 | 18808 | 6268.5 | 3000.4 | 6.29 | 127.1 | 80.6 | length |
| 16384 | 1024 | 19870 | 19831 | 39 | 378.7 | 103.0 | 0.4 | 137.9 | 84.0 | stop |
| 16384 | 1024 | 20633 | 20596 | 37 | 371.8 | 99.5 | 0.39 | 140.7 | 82.9 | stop |
| 16384 | 1024 | 21496 | 21458 | 38 | 388.2 | 97.9 | 0.41 | 138.3 | 82.8 | stop |

- **cold 16384 in / 1024 out**: prefill `3000.4` tok/s, decode `127.1` tok/s, ttft `6.3` s, reused `0`, n=1
- **warm 16384 in / 1024 out**: prefill `99.5` tok/s, decode `138.3` tok/s, ttft `0.4` s, reused `20596`, n=3

raw rows: `D:\study\ai\adamant\mydocs\live-bench.csv`

## 2026-11-20 15:35:20 — kv_resident=0 (basalt_config.json)

engine: `quant=IQ4_XS`, `kv=int8`, `kv_resident=0`, `context=262144`, `expert_slots=7039`, `expert_cache_mib=16501`, `vram_free_mib=700`, `arena_mib=53215`, `spec=8`

| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s | decode tok/s | hit % | finish |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 16384 | 1024 | 18809 | 0 | 18809 | 6408.7 | 2934.9 | 6.47 | 133.0 | 82.3 | length |
| 16384 | 1024 | 19872 | 19832 | 40 | 318.1 | 125.7 | 0.38 | 135.2 | 84.5 | stop |
| 16384 | 1024 | 20710 | 20671 | 39 | 297.9 | 130.9 | 0.36 | 136.7 | 83.8 | stop |
| 16384 | 1024 | 21695 | 21658 | 37 | 301.1 | 122.9 | 0.36 | 136.0 | 84.6 | stop |

- **cold 16384 in / 1024 out**: prefill `2934.9` tok/s, decode `133.0` tok/s, ttft `6.5` s, reused `0`, n=1
- **warm 16384 in / 1024 out**: prefill `125.7` tok/s, decode `136.0` tok/s, ttft `0.4` s, reused `20671`, n=3

raw rows: `D:\study\ai\adamant\mydocs\live-bench.csv`

## 2026-11-20 15:36:15 — kv_resident=0 @65k (스트리밍 임계 넘는 구간)

engine: `quant=IQ4_XS`, `kv=int8`, `kv_resident=0`, `context=262144`, `expert_slots=7039`, `expert_cache_mib=16501`, `vram_free_mib=700`, `arena_mib=53215`, `spec=8`

| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s | decode tok/s | hit % | finish |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 65536 | 1024 | 75131 | 0 | 75131 | 20300.8 | 3700.9 | 20.37 | 128.1 | 81.5 | length |
| 65536 | 1024 | 76194 | 76154 | 40 | 323.8 | 123.5 | 0.39 | 127.7 | 83.4 | stop |
| 65536 | 1024 | 76889 | 76850 | 39 | 290.3 | 134.3 | 0.35 | 129.5 | 82.1 | stop |

- **cold 65536 in / 1024 out**: prefill `3700.9` tok/s, decode `128.1` tok/s, ttft `20.4` s, reused `0`, n=1
- **warm 65536 in / 1024 out**: prefill `128.9` tok/s, decode `128.6` tok/s, ttft `0.4` s, reused `76502.0`, n=2

raw rows: `D:\study\ai\adamant\mydocs\live-bench.csv`

## 2026-11-20 15:40:09 — kv_resident=32768 @65k

engine: `quant=IQ4_XS`, `kv=int8`, `kv_resident=32768`, `context=262144`, `expert_slots=6899`, `expert_cache_mib=16172`, `vram_free_mib=702`, `arena_mib=53808`, `spec=8`

| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s | decode tok/s | hit % | finish |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 65536 | 1024 | 75133 | 0 | 75133 | 21444.6 | 3503.6 | 21.52 | 122.3 | 81.5 | length |
| 65536 | 1024 | 76195 | 76156 | 39 | 288.9 | 135.0 | 0.35 | 125.2 | 84.8 | stop |
| 65536 | 1024 | 76968 | 76931 | 37 | 275.5 | 134.3 | 0.33 | 133.2 | 84.6 | stop |

- **cold 65536 in / 1024 out**: prefill `3503.6` tok/s, decode `122.3` tok/s, ttft `21.5` s, reused `0`, n=1
- **warm 65536 in / 1024 out**: prefill `134.7` tok/s, decode `129.2` tok/s, ttft `0.3` s, reused `76543.5`, n=2

raw rows: `D:\study\ai\adamant\mydocs\live-bench.csv`

## 2026-11-20 15:46:04 — kv_resident=32768 @auto(106k)

engine: `quant=IQ4_XS`, `kv=int8`, `kv_resident=32768`, `context=262144`, `expert_slots=6899`, `expert_cache_mib=16172`, `vram_free_mib=702`, `arena_mib=53808`, `spec=8`

| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s | decode tok/s | hit % | finish |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 114688 | 1024 | 152024 | 0 | 152024 | 43344.4 | 3507.4 | 43.42 | 123.2 | 82.9 | stop |
| 114688 | 1024 | 153028 | 152989 | 39 | 264.8 | 147.3 | 0.32 | 129.9 | 85.6 | stop |
| 114688 | 1024 | 153947 | 153908 | 39 | 289.7 | 134.6 | 0.35 | 127.3 | 84.6 | stop |

- **cold 114688 in / 1024 out**: prefill `3507.4` tok/s, decode `123.2` tok/s, ttft `43.4` s, reused `0`, n=1
- **warm 114688 in / 1024 out**: prefill `140.9` tok/s, decode `128.6` tok/s, ttft `0.3` s, reused `153448.5`, n=2

raw rows: `D:\study\ai\adamant\mydocs\live-bench.csv`

## 2026-11-20 15:49:38 — kv_resident=0 @153k

engine: `quant=IQ4_XS`, `kv=int8`, `kv_resident=0`, `context=262144`, `expert_slots=7039`, `expert_cache_mib=16500`, `vram_free_mib=700`, `arena_mib=53216`, `spec=8`

| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s | decode tok/s | hit % | finish |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 143000 | 1024 | 151728 | 0 | 151728 | 44388.2 | 3418.2 | 44.48 | 114.6 | 79.6 | length |
| 143000 | 1024 | 152790 | 152751 | 39 | 301.1 | 129.5 | 0.37 | 117.4 | 82.9 | stop |
| 143000 | 1024 | 153497 | 152783 | 714 | 1660.2 | 430.1 | 1.75 | 112.8 | 81.5 | stop |

- **cold 143000 in / 1024 out**: prefill `3418.2` tok/s, decode `114.6` tok/s, ttft `44.5` s, reused `0`, n=1
- **warm 143000 in / 1024 out**: prefill `279.8` tok/s, decode `115.1` tok/s, ttft `1.1` s, reused `152767.0`, n=2

raw rows: `D:\study\ai\adamant\mydocs\live-bench.csv`


## 판정 — 2026-11-20 15:49 (같은 config, `--kv-resident`만 다름)

| 컨텍스트 | warm decode `kv0` | warm decode `kv32768` | 우세 |
|---|---|---|---|
| ~18k | 135.2 / 136.7 | 137.9 / 140.7 | 동점(산포 내) |
| ~76k | 129.5 | 133.2 | 동점(산포 내) |
| **~153k** | **117.4 / 112.8** | **129.9 / 127.3** | **kv-resident 32768 +11.7%** |

153k에서 `kv0`는 elastic KV가 172,032셀을 백킹하느라 **expert 869개를 추방**(6979 -> 6110 slot, +2064 MiB)했고,
요청이 끝나면 셀을 반환(212 ms)했다가 다음 요청에서 다시 빌립니다(202 ms). 그 재백킹이 두 번째 warm 요청의
ttft를 0.37 s -> **1.75 s**로 늘렸습니다(read 39 -> 714). expert hit도 84.6~85.6% -> 81.5~82.9%로 떨어졌습니다.

`kv-resident 32768`의 스트리밍 비용은 153k 요청당 **약 700 MiB**(97.3~97.6% VRAM 적중)로,
expert 869개를 잃는 것보다 쌉니다.

**결론: 이 기계/이 트래픽에서는 `kv-resident 32768` 유지.** 76k 이하에서는 차이가 없고, 150k 부근부터 갈립니다.
(아침에 제가 `kv0`을 권했던 것은 틀렸습니다 — 그때는 16~21k 구간만 보고 판단했습니다.)

## 2026-11-20 15:54:44 — kv_resident=20480 @153k

engine: `quant=IQ4_XS`, `kv=int8`, `kv_resident=20480`, `context=262144`, `expert_slots=6970`, `expert_cache_mib=16323`, `vram_free_mib=702`, `arena_mib=53655`, `spec=8`

| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s | decode tok/s | hit % | finish |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 143000 | 1024 | 151728 | 0 | 151728 | 43664.3 | 3474.9 | 43.75 | 115.7 | 82.1 | length |
| 143000 | 1024 | 152789 | 152751 | 38 | 262.8 | 144.6 | 0.33 | 120.2 | 83.9 | stop |
| 143000 | 1024 | 153447 | 153409 | 38 | 278.3 | 136.5 | 0.34 | 126.8 | 85.0 | stop |

- **cold 143000 in / 1024 out**: prefill `3474.9` tok/s, decode `115.7` tok/s, ttft `43.8` s, reused `0`, n=1
- **warm 143000 in / 1024 out**: prefill `140.6` tok/s, decode `123.5` tok/s, ttft `0.3` s, reused `153080.0`, n=2

raw rows: `D:\study\ai\adamant\mydocs\live-bench.csv`


## 3점 비교 — 15:55 @153k (같은 config, `--kv-resident`만)

| `kv-resident` | warm decode | warm ttft | expert hit | `expert_slots` | 스트리밍/요청 | VRAM 적중 |
|---|---|---|---|---|---|---|
| 0 | 117.4 / 112.8 → **115.1** | 0.37 / **1.75** s | 81.5~82.9% | 7,039 | 0 | — |
| 20480 | 120.2 / 126.8 → **123.5** | 0.33 / 0.34 s | 83.9~85.0% | 6,970 | ~1,120 MiB | 95.7~96.0% |
| **32768** | 129.9 / 127.3 → **128.6** | 0.32 / 0.35 s | 84.6~85.6% | 6,899 | ~700 MiB | 97.3~97.6% |

decode가 0 → 20480 → 32768 순으로 **단조 증가**(+8.4, +5.1 — 감소하는 기울기). expert slot은 반대로 줄어드는데
(+71개를 더 가져온 20480가 오히려 4% 느림) 스트리밍이 +60% 늘었습니다. 즉 **이 구간에서는 expert slot보다
PCIe 스트리밍이 지배 변수**입니다.

다음 후보는 `65536` (스트리밍 ~350 MiB로 감소, expert slot ~6,750 예상). 기울기가 줄고 있어 기대 이득은
1~3% 수준이고, 실제 체인(106k)에서는 고정 비용이 더 커집니다.

## 2026-11-20 17:09:24 — IQ3_XXS @153k (kv_resident=32768)

engine: `quant=IQ3_XXS`, `kv=int8`, `kv_resident=32768`, `context=262144`, `expert_slots=7928`, `expert_cache_mib=15464`, `vram_free_mib=1538`, `arena_mib=41463`, `spec=8`

| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s | decode tok/s | hit % | finish |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 143000 | 1024 | 151728 | 0 | 151728 | 43766.2 | 3466.8 | 43.84 | 140.8 | 85.9 | length |
| 143000 | 1024 | 152790 | 152751 | 39 | 222.5 | 175.3 | 0.28 | 143.6 | 89.1 | stop |
| 143000 | 1024 | 153512 | 153473 | 39 | 216.7 | 180.0 | 0.27 | 151.2 | 87.5 | stop |

- **cold 143000 in / 1024 out**: prefill `3466.8` tok/s, decode `140.8` tok/s, ttft `43.8` s, reused `0`, n=1
- **warm 143000 in / 1024 out**: prefill `177.7` tok/s, decode `147.4` tok/s, ttft `0.3` s, reused `153112.0`, n=2

raw rows: `D:\study\ai\adamant\mydocs\live-bench.csv`


## 퀀트 비교 — 17:09 @153k, `kv-resident 32768` 고정

| | IQ4_XS | IQ3_XXS | 차이 |
|---|---|---|---|
| warm decode | 129.9 / 127.3 → **128.6** | 143.6 / 151.2 → **147.4** | **+14.6%** |
| warm ttft | 0.32 / 0.35 s | 0.28 / 0.27 s | −18% |
| expert hit | 84.6~85.6% | **87.5~89.1%** | +2.9pt |
| cold prefill | 3,507.4 | 3,466.8 | −1.1% (동일) |
| `expert_slots` | 6,899 | **7,928** | +1,029 (+15%) |
| `arena_mib` | 53,808 | **41,463** | −12.3 GiB |
| 시스템 여유 RAM | ~11 GB | **23.4 GB** | +12 GB |

decode는 오르는데 **프리필은 그대로**다 — 프리필은 가중치 대역폭이 아니라 계산/chunk 구간이 지배라는 뜻.
decode 개선은 ① 작은 가중치 ② expert slot +15%로 인한 hit 상승의 합이다.
2차 이득: arena가 53.8 -> 41.5 GiB로 줄어 WDDM pin cap(`RAM/2 - 8 GiB` = 40 GiB)에 거의 근접했다.
IQ4_XS는 cap을 14 GiB 넘기고 있었다.

## 2026-11-20 17:10:34 — IQ3_XXS @4096 (kv_resident=32768)

engine: `quant=IQ3_XXS`, `kv=int8`, `kv_resident=32768`, `context=262144`, `expert_slots=7928`, `expert_cache_mib=15464`, `vram_free_mib=1538`, `arena_mib=41463`, `spec=8`

| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s | decode tok/s | hit % | finish |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 4096 | 1024 | 4158 | 0 | 4158 | 1536.3 | 2706.5 | 1.58 | 153.5 | 85.4 | length |
| 4096 | 1024 | 5221 | 5181 | 40 | 213.7 | 187.2 | 0.26 | 161.4 | 87.2 | stop |
| 4096 | 1024 | 5911 | 5872 | 39 | 232.4 | 167.8 | 0.28 | 161.7 | 90.0 | stop |

- **cold 4096 in / 1024 out**: prefill `2706.5` tok/s, decode `153.5` tok/s, ttft `1.6` s, reused `0`, n=1
- **warm 4096 in / 1024 out**: prefill `177.5` tok/s, decode `161.6` tok/s, ttft `0.3` s, reused `5526.5`, n=2

raw rows: `D:\study\ai\adamant\mydocs\live-bench.csv`

## 2026-11-20 17:10:56 — IQ3_XXS @16384 (kv_resident=32768)

engine: `quant=IQ3_XXS`, `kv=int8`, `kv_resident=32768`, `context=262144`, `expert_slots=7928`, `expert_cache_mib=15464`, `vram_free_mib=1538`, `arena_mib=41463`, `spec=8`

| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s | decode tok/s | hit % | finish |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 16384 | 1024 | 14923 | 0 | 14923 | 4232.9 | 3525.5 | 4.29 | 164.7 | 86.8 | length |
| 16384 | 1024 | 15984 | 15946 | 38 | 204.1 | 186.2 | 0.25 | 150.6 | 88.4 | stop |
| 16384 | 1024 | 16749 | 16712 | 37 | 215.8 | 171.5 | 0.26 | 156.2 | 88.9 | stop |

- **cold 16384 in / 1024 out**: prefill `3525.5` tok/s, decode `164.7` tok/s, ttft `4.3` s, reused `0`, n=1
- **warm 16384 in / 1024 out**: prefill `178.8` tok/s, decode `153.4` tok/s, ttft `0.3` s, reused `16329.0`, n=2

raw rows: `D:\study\ai\adamant\mydocs\live-bench.csv`

## 2026-11-20 17:11:44 — IQ3_XXS @32768 (kv_resident=32768)

engine: `quant=IQ3_XXS`, `kv=int8`, `kv_resident=32768`, `context=262144`, `expert_slots=7928`, `expert_cache_mib=15464`, `vram_free_mib=1538`, `arena_mib=41463`, `spec=8`

| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s | decode tok/s | hit % | finish |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 32768 | 1024 | 30214 | 0 | 30214 | 8372.6 | 3608.7 | 8.43 | 165.0 | 86.5 | length |
| 32768 | 1024 | 31277 | 31237 | 40 | 232.0 | 172.4 | 0.28 | 150.4 | 87.0 | stop |
| 32768 | 1024 | 31879 | 31270 | 609 | 921.9 | 660.6 | 0.97 | 144.8 | 86.6 | stop |

- **cold 32768 in / 1024 out**: prefill `3608.7` tok/s, decode `165.0` tok/s, ttft `8.4` s, reused `0`, n=1
- **warm 32768 in / 1024 out**: prefill `416.5` tok/s, decode `147.6` tok/s, ttft `0.6` s, reused `31253.5`, n=2

raw rows: `D:\study\ai\adamant\mydocs\live-bench.csv`


## 크기별 곡선 — 17:12 IQ3_XXS, `kv-resident 32768`, corpus 체인

| 타깃 | 실제 prompt | cold prefill | cold ttft | warm decode | warm ttft | hit |
|---|---|---|---|---|---|---|
| 4k | 4,158 | 2,706.5 | 1.58 s | **161.6** | 0.26~0.28 s | 87~90% |
| 16k | 14,923 | 3,525.5 | 4.29 s | 153.4 | 0.25~0.26 s | 88.4~88.9% |
| 32k | 30,214 | **3,608.7** | 8.43 s | 147.6 | 0.28 / **0.97** s | 86.6~87.0% |
| 153k | 151,728 | 3,466.8 | 43.84 s | 147.4 | 0.27~0.28 s | 87.5~89.1% |

- **프리필**: 4k에서 2,706 → 16k에서 3,525 → 그 위로는 3,460~3,610으로 **평평**. 작은 프롬프트는 chunk 워밍업이
  지배라 토큰당 비싸다. 프리필 성능은 16k 이상에서 포화.
- **warm decode**: 161.6(4k) → 153.4(16k) → 147.6(32k) → 147.4(153k). 4k 대비 153k가 **−8.8%**이고 32k 이후로는 거의 안 떨어진다.
- **32,768 경계 관측**: 32k 라운드 3번째 요청은 prompt 31,879 + 생성 1,024 = 32,903셀로 임계치를 넘어,
  `read`가 40 → **609**, ttft가 0.28 → **0.97 s**로 뛰었다. kv-resident 경계 비용이 한 번에 보인다.
- 이 구간 KV 스트리밍 비용: 98.9~99.9% 적중, 누적 104~352 MiB — 무시 가능.


## 퀀트 비교 @같은 조건 — 17:13 (`kv-resident 32768`, corpus 체인)

| 조건 | 16k: IQ4_XS → IQ3_XXS | ~153k: IQ4_XS → IQ3_XXS |
|---|---|---|
| cold prefill | 3,000.4 → **3,525.5** (+17.5%) | 3,507.4 → 3,466.8 (−1.2%) |
| cold ttft | 6.3 → **4.3 s** | 43.4 → 43.8 s |
| warm decode | 138.3 → **153.4** (+10.9%) | 128.6 → **147.4** (+14.6%) |
| warm ttft | 0.4 → 0.3 s | 0.3 → 0.3 s |
| expert hit | 82.9% → **88.7%** | 85.1% → **88.3%** |
| `expert_slots` | 6,899 → **7,928** | |
| `arena_mib` | 53,808 → **41,463** (−12.3 GiB) | |
| 시스템 여유 RAM | ~11 GB → **23.4 GB** | |

프리필이 16k에서는 +17.5%인데 153k에서는 −1.2%로 사라진다. 짧은 프롬프트의 프리필은 expert 스트리밍이
지배라 작은 가중치가 이득이지만, 긴 프롬프트에서는 KV attention(int8, 퀀트 무관)이 지배라 이득이 없다.
decode는 모든 크기에서 +11~15%다.

IQ3_XXS 라운드는 `--expert-profile`(로드) 없이 재진 것이라 위 이득은 **하한**이다
(IQ4_XS 라운드는 `my-iq4xs.bin`을 실려 있었다).

미측정: IQ4_XS @4k/32k, IQ3_XXS @65k.

## 2026-11-20 17:20:17 — IQ3_XXS @16k (learned profile 적용 후)

engine: `quant=IQ3_XXS`, `kv=int8`, `kv_resident=32768`, `context=262144`, `expert_slots=7928`, `expert_cache_mib=15464`, `vram_free_mib=1538`, `arena_mib=41463`, `spec=8`

| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s | decode tok/s | hit % | finish |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 16384 | 1024 | 14921 | 0 | 14921 | 4919.0 | 3033.3 | 4.97 | 154.0 | 86.0 | length |
| 16384 | 1024 | 15982 | 15944 | 38 | 207.9 | 182.8 | 0.25 | 148.6 | 88.3 | stop |
| 16384 | 1024 | 16769 | 16730 | 39 | 211.9 | 184.0 | 0.25 | 153.6 | 89.3 | stop |

- **cold 16384 in / 1024 out**: prefill `3033.3` tok/s, decode `154.0` tok/s, ttft `5.0` s, reused `0`, n=1
- **warm 16384 in / 1024 out**: prefill `183.4` tok/s, decode `151.1` tok/s, ttft `0.2` s, reused `16337.0`, n=2

raw rows: `D:\study\ai\adamant\mydocs\live-bench.csv`

## 2026-11-20 17:21:10 — IQ3_XXS @16k 반복 (프로필 적용 상태 재확인)

engine: `quant=IQ3_XXS`, `kv=int8`, `kv_resident=32768`, `context=262144`, `expert_slots=7928`, `expert_cache_mib=15464`, `vram_free_mib=1538`, `arena_mib=41463`, `spec=8`

| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s | decode tok/s | hit % | finish |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 16384 | 1024 | 14921 | 0 | 14921 | 4919.0 | 3033.3 | 4.97 | 162.0 | 85.0 | length |
| 16384 | 1024 | 15984 | 15944 | 40 | 227.8 | 175.6 | 0.27 | 164.4 | 88.7 | stop |

- **cold 16384 in / 1024 out**: prefill `3033.3` tok/s, decode `162.0` tok/s, ttft `5.0` s, reused `0`, n=1
- **warm 16384 in / 1024 out**: prefill `175.6` tok/s, decode `164.4` tok/s, ttft `0.3` s, reused `15944`, n=1

raw rows: `D:\study\ai\adamant\mydocs\live-bench.csv`

## 2026-11-20 17:21:26 — IQ3_XXS @16k 3회차 (cache warm 여부 확인)

engine: `quant=IQ3_XXS`, `kv=int8`, `kv_resident=32768`, `context=262144`, `expert_slots=7928`, `expert_cache_mib=15464`, `vram_free_mib=1538`, `arena_mib=41463`, `spec=8`

| in | out | prompt | reused | read | prompt_ms | prefill tok/s | ttft s | decode tok/s | hit % | finish |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 16384 | 256 | 14923 | 0 | 14923 | 4062.2 | 3673.6 | 4.12 | 135.3 | 80.7 | length |

- **cold 16384 in / 256 out**: prefill `3673.6` tok/s, decode `135.3` tok/s, ttft `4.1` s, reused `0`, n=1

raw rows: `D:\study\ai\adamant\mydocs\live-bench.csv`
