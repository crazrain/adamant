# 요청: 업스트림 커밋 bfe266fd의 adamant 기대 효과 분석

# 우리 상황 (실측 기반)
- RTX 4090 (sm_89, 100W), Qwen3.8-Flash-Next, 단일 슬롯 서빙, CPU/RAM Expert 티어.
- 실사용 컨텍스트 4K~145K, max-context 262,144. 팩 IQ3_XXS 기본(kv-resident 0, elastic off).
- 오늘 prefill 실측: 4k 3,087 / 16k 3,697 / 32k 3,725 t/s. agent decode(34k) 178.5 t/s.
- adamant의 qsa_select.cu는 업스트림 패치 전(34f4c3bb)과 바이트 동일.

# 대상 커밋
bfe266fd "prefill: parallelize wide QSA threshold selection" — qsa_select.cu +75/−40,
parity test(qsa_topk_parity.cpp) +46. 내용 전문:

1) 신규 device 함수 — warp 병렬 스캔으로 radix digit 선택:
```cpp
__device__ __forceinline__ void choose_topk_digit(const int* bins, int64_t width, int above,
                                                  int& digit, int& above_digit) {
    const int lane = threadIdx.x & 31;
    int h[8], loc = 0;
    for (i=0..7) { h[i] = bins[lane*8+i]; loc += h[i]; }   // lane l owns bins 8l..8l+7
    int sfx = loc;                                          // inclusive suffix over lanes >= l
    for (o=1..16) { y=__shfl_down_sync(full,sfx,o); if(lane+o<32) sfx+=y; }
    int cum = above + sfx - loc;
    int d=-1, ca=0;
    for (i=7..0) { if (d<0 && cum+h[i]>=width) { d=lane*8+i; ca=cum; } cum+=h[i]; }
    hit=__ballot_sync(full, d>=0);
    if (hit) { src=31-__clz(hit); d=__shfl(d,src); ca=__shfl(ca,src); }
    else { d=0; ca=above+sfx-h[0]; }
    if (lane==0) { digit=d; above_digit=ca; }
}
```
2) block_topk_reg_kernel: 인라인 warp scan(동일 알고리즘)을 함수 호출로 치환(무의미 리팩터).
3) **block_topk_wide_kernel: 스레드 1개당 256-bin 직렬 루프 → 위 warp scan 치환** (실질 변경):
```cpp
// 전: if (t == 0) { int cum=above, d=255; for(; d>0; --d){ if(cum+hist[0][d]>=width) break; cum+=hist[0][d]; } s_digit=d; s_above=cum; }
// 후: if (warp == 0) choose_topk_digit(hist[0], width, above, s_digit, s_above);
```

# 호출 경로 실측 (adamant qsa_select.cu dispatch, 라인 1195~1218)
- radix topk는 4 passes (shift 24,16,8,0) — wide 커널은 pass마다 위 선택을 했고, 전에는 1개 스레드가 최대 256회 종속 반복, 나머지 1023스레드는 __syncthreads 대기.
- wide 커널 발동 조건: `reach > TK_T*TK_PER` = max_blocks > 1024×33 = 33,792 blocks(≈135,168 cells) **그리고** nq > CL_MAXQ(16, 그 이하 decode 윈도우는 cluster 경로) **그리고** active_blocks ≥ 4,608(그 미만은 ref 커널).
- 즉 wide = "쿼리 17개 이상 × 컨텍스트 ~135K cells 초과" — 우리 실사용 대역(4K~145K)에서는 135K~145K 상단과 262K 설정 시 최상단만 해당.
- parity test는 선택 IDs를 GPU reference + 독립 CPU selector 양쪽에 batch 폭 전체로 대조.

# 질문 (각 항목 근거와 함께)
1. wide 커널 1회 실행에서 이 직렬 선택(4 pass × 최대 256회)이 차지하는 시간 규모를 어떻게 추정하나? 커널 전체(1,024스레드가 점수 키 재읽기+히스토그램) 대비 비율과, 이 패치로 기대할 수 있는 wide 커널 자체 단축률을 범위로 말해줘.
2. 우리 워크로드(4K~145K 실사용, agent decode 34K, prefill 32K)에서 wide 경로는 얼마나 타나? 엔드투엔드 prefill/decode t/s에 보이는 변화는 대략 어느 수준일 것으로 예상하나 — "체감 불가"인지 "장문 prefill에서만 측정 가능"인지.
3. 수치 등가성: warp scan과 직렬 루프의 선택 결과가 항상 동일한가? 경계 조건(width 정확히 일치, 빈 bin, d=0 폴백의 `above+sfx-h[0]`)에서 차이가 날 수 있으면 그 자리를 말해줘. 다른 점수에서 다른 top-k id가 나올 가능성이 있는지.
4. 권고: 이걸 지금 그대로 독립 포팅하는 게 맞나, 아니면 우리 실측 대역(135K+)이 넓지 않으므로 측정 우선/보류가 맞나? sm_89 관점 리스크도.
