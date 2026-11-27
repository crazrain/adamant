# Tree Speculation 도입 가치 검토 및 0단계 설계

## 종합 판정

**Tree speculation은 실험할 가치가 있지만, 현재 계획의 7~11일 전체 투자를 승인할 단계는 아니에요.** 0단계 오라클 실험은 진행하는 것을 권장하고, 결과가 좋을 때만 기존 다중 행 검증을 이용한 1단계 프로토타입으로 넘어가는 것이 좋아요.

현재 엔진은 이미 MTP만으로 상당한 성능 개선을 달성했어요. 특히 spec 4와 spec 8의 차이가 워크로드별로 다르다는 점이 중요해요. Tree speculation이 모든 요청에서 이득을 주는 구조는 아닐 가능성이 높아요.

권장 진행 순서는 다음과 같아요.

1. 0단계: branch-aware 오프라인 오라클
2. 저비용 대안: window 및 DraftPolicy 최적화
3. 1단계: root top-2 두 체인 프로토타입
4. suffix 기반 다중 후보 실험
5. 기존 다중 행 검증으로 full tree 프로토타입
6. 실측 결과가 충분할 때만 전용 tree attention 커널

---

# Q1. 단계 계획과 0단계 오라클 설계

## 1.1 0단계가 첫 단계로 적절한가?

**동의해요. 다만 단순한 로그 재생이 아니라 counterfactual branch replay여야 해요.**

현재 MTP는 각 위치에서 greedy token 하나와 확률값만 내요. 따라서 기존 실행 기록에 남아 있는 선형 드래프트만으로 top-2 트리의 실제 수용률을 계산할 수는 없어요.

이유는 형제 노드의 드래프트가 서로 다른 prefix를 가지기 때문이에요.

예를 들어 기존 경로가 다음과 같다고 해볼게요.

```text
현재 prefix
    |
    A
    |
    B
    |
    C
    |
    D
```

Top-2를 적용하면 다음과 같이 돼요.

```text
현재 prefix
    |
    +--- A1
    |     |
    |     B1
    |     |
    |     C1
    |
    +--- A2
          |
          B2
          |
          C2
```

A2에서 시작하는 B2는 A1에서 생성한 B1과 독립적인 드래프트예요. 따라서 기존 선형 실행에서 기록한 B1을 A2의 자식으로 재사용하면 안 돼요.

정확한 오라클은 각 branch prefix에 대해 Drafter를 다시 실행해야 해요. Target 모델도 해당 branch prefix에서 실제 다음 토큰을 계산해야 해요.

여기서 중요한 구분이 있어요.

- 로그 기반 재생: 기존 경로의 통계와 top-2 coverage를 분석하는 용도.
- Branch-aware replay: 형제 branch의 Drafter 및 Target을 실제로 재실행하는 정확한 오라클.

두 번째가 Tree speculation의 실제 성능 가능성을 평가하는 데 필요해요.

## 1.2 0단계에서 수집할 데이터

엔진에 큰 CUDA 변경은 필요 없어요. CPU 측 trace 수집과 결정적 재실행 기능으로 시작하면 돼요.

### A. 요청 단위 정보

```text
request_id
prompt_hash
committed_token_history
model_hash
quantization
context_length
seed
sampling_parameters
spec_window
```

실제 replay를 위해서는 prompt 또는 재구성 가능한 token history가 필요해요. 해시만 저장해서는 안 돼요.

### B. Speculative round 정보

```text
round_id
committed_length
drafter_type       // MTP or suffix
selected_window
policy_decision
num_drafts_offered
num_drafts_accepted
num_relaxed_kept
bonus_token
correction_token
committed_tokens
```

현재 존재하는 qfn_finish 로그도 그대로 활용하면 좋아요.

### C. MTP 노드별 정보

```text
node_id
parent_node_id
depth
input_prefix_hash
top1_token
top1_probability
top2_token
top2_probability
drafter_time_us
```

중요한 부분은 branch별 top-2를 수집해야 한다는 점이에요.

기존 `sample_greedy_top_prob`는 top-1과 확률만 내므로, 오라클에서는 top-2를 추가로 계산하는 진단용 경로가 필요해요. 실제 런타임 커널을 변경할 필요는 없어요. 기존 logits를 CPU로 가져와 처리하거나 별도 진단용 reduction을 사용할 수 있어요.

다만 모든 branch에 대한 top-2는 branch prefix에서 Drafter를 재실행한 결과여야 해요.

### D. Target 검증 정보

각 branch node에서 Target의 실제 다음 토큰을 기록해요.

```text
node_id
target_argmax_token
target_top1_probability
target_forward_time_us
```

Greedy 모드에서는 target argmax만으로 정확한 승인 경로를 결정할 수 있어요.

Sampling 모드까지 지원하려면 sampling probability와 acceptance rule을 추가해야 하므로 첫 실험에서는 제외하는 것을 권장해요.

### E. MoE 및 메모리 정보

이 엔진에서는 이 데이터가 특히 중요해요.

```text
node_id
layer_id
routed_expert_ids
expert_cache_hit
expert_cache_miss
expert_reload_bytes
expert_eviction_count
kv_read_bytes
kv_write_bytes
```

현재 전문가 24,576개 중 7,932개만 VRAM에 상주하고 있어요. 나머지는 pinned RAM에 존재하지만 branch가 늘어나면 서로 다른 Expert가 선택될 가능성이 커져요.

Tree speculation의 추가 비용은 attention만이 아니에요. Expert cache miss와 RAM→GPU 전송 증가도 반드시 측정해야 해요.

## 1.3 오프라인 오라클 계산

각 노드에서 다음을 수행해요.

1. 해당 노드의 prefix로 MTP Drafter를 실행해요.
2. Top-2 후보를 얻어요.
3. 각 자식 prefix에서 Drafter를 다시 실행해요.
4. 모든 후보 노드의 Target argmax를 계산해요.
5. Target argmax와 일치하는 자식으로만 승인 경로를 진행해요.
6. 자식이 없거나 일치하는 후보가 없으면 Target argmax를 correction token으로 사용해요.
7. 선택된 경로 전체가 승인되면 leaf의 Target 다음 토큰을 bonus token으로 추가해요.

개념적인 의사코드는 다음과 같아요.

```cpp
Node verify_node(Node& node) {
    auto target = target_argmax(node.prefix);

    for (auto& child : node.children) {
        if (child.token == target) {
            return verify_node(child);
        }
    }

    node.correction_token = target;
    node.accepted = false;
    return node;
}
```

이것은 greedy tree verification의 핵심 개념을 표현한 의사코드예요. 실제 구현에서는 leaf 도달, accepted path 길이, bonus token 처리 및 KV 상태를 별도로 관리해야 해요.

## 1.4 반드시 통제해야 할 편향

| 편향 | 문제 | 통제 방법 |
|---|---|---|
| 보너스 토큰 | 완전 승인된 경로에서 추가되는 bonus를 누락 | 모든 tree leaf의 bonus 비용과 획득 토큰 계산 |
| Target 비용 | Tree의 모든 branch를 검증하는 비용 누락 | Target node 수와 실제 forward 비용 산정 |
| KV 롤백 | 승인되지 않은 branch의 KV를 계산에 포함 | 승인 경로만 commit하는 시뮬레이션 |
| Drafter 상태 | 형제 branch가 동일한 MTP 상태를 공유 | branch별 상태 snapshot 또는 재실행 |
| Relaxed drafting | 기존 승인 규칙과 strict greedy가 혼합 | strict와 relaxed 결과를 별도 집계 |
| Expert routing | branch가 다양한 Expert를 호출하는 비용 누락 | branch별 Expert miss 및 reload 추적 |
| Context 편향 | 짧은 context 위주로 평가 | 4K/16K/32K/128K 이상으로 층화 |
| 프롬프트 편향 | 특정 fixture에만 최적화 | conv/struct/prose 및 실제 요청 trace 분리 |

### 특히 bonus token 문제

기존 선형 드래프트가 완전히 승인되면 마지막 위치에서 bonus token 하나를 추가로 얻을 수 있어요.

Tree에서도 승인된 경로의 leaf에서 bonus를 얻어야 해요. 단순히 승인된 tree edge의 수만 비교하면 실제 생성 토큰 수가 달라져요.

### KV rollback 문제

기존 선형 구조에서는 승인 깊이에 따라 KV 길이를 줄이면 돼요.

Tree에서는 승인 경로와 물리적으로 연속된 메모리 위치가 일치하지 않을 수 있어요. 따라서 오라클은 branch별 KV 공간을 독립적으로 관리하고 승인 경로만 남기는 것으로 계산해야 해요.

### Drafter 상태 문제

MTP가 이전 토큰에서 계산한 hidden state 또는 내부 상태를 이어받는다면 branch별로 독립적인 상태가 필요해요.

기존 선형 경로의 Drafter 상태를 sibling branch에 재사용하면 잘못된 분포를 만들게 돼요.

상태를 복제할 수 없다면 각 branch prefix에서 Drafter를 다시 실행해야 해요.

## 1.5 0단계의 성공 기준

현재 제안된 수용률 +5pp 기준은 유지할 수 있어요. 하지만 수용률만으로 다음 단계 진입을 결정하면 안 돼요.

최소한 다음 지표가 필요해요.

| 지표 | 목적 |
|---|---|
| Top-2 coverage | Target argmax가 후보에 포함되는 비율 |
| Accepted depth | 실제 승인 경로 깊이 |
| Tokens per round | Bonus 포함 실질 생성 토큰 |
| Nodes per round | 검증해야 할 전체 branch node 수 |
| Draft cost | 전체 branch 생성 비용 |
| Target verify cost | 전체 node 검증 비용 |
| Expert reload bytes | 추가 Expert 전송 비용 |
| KV read bytes | Prefix 중복 접근 비용 |

제가 제안하는 추가 게이트는 다음과 같아요.

- Coverage 및 승인 토큰 수가 기존보다 최소 5pp 개선.
- 검증 node 증가와 Draft 비용을 반영한 예상 순이득이 양수.
- 실제 E2E 처리량이 개선될 가능성이 충분할 것.

가능하면 5~10%의 예상 처리량 개선을 1단계 진입 기준으로 잡는 것이 좋아요.

**0단계 결론: 진행 권장. 단, 기존 로그의 단순 재생이 아니라 branch-aware oracle replay를 구현해야 해요.**

---

# Q2. 기존 다중 행 검증으로 먼저 실험할 가치가 있는가?

**가치가 있어요. 오히려 커스텀 CUDA 커널보다 먼저 해봐야 해요.**

현재 `batch.cpp`에 다중 행 동시 검증 경로가 존재한다는 점이 큰 장점이에요.

각 branch를 별도 row로 취급하면 새로운 tree attention 커널 없이도 검증 가능성을 볼 수 있어요.

예를 들어 root top-2에서 두 가지 후보를 만들어요.

```text
            Prefix
              |
        +-----+-----+
        |           |
        A           B
        |           |
       A1          B1
        |           |
       A2          B2
        |           |
       A3          B3
```

두 chain을 별도 row로 검증하는 방식이에요.

## 2.1 장점

- 기존 다중 행 검증 경로를 재사용할 수 있어요.
- Tree mask 구현이 필요하지 않아요.
- 기존 linear verifier와 결과를 비교하기 쉬워요.
- 실제 branch 수에 따른 처리량 변화를 측정할 수 있어요.
- Tree kernel 구현 전에 병목이 어디에 있는지 알 수 있어요.

## 2.2 Prefix KV 중복 읽기 비용

여기서 중요한 것은 논리적 KV 읽기와 실제 DRAM 읽기를 구분하는 거예요.

한 레이어의 Prefix KV 용량은 대략 다음과 같아요.

```text
KV_bytes_per_layer =
    2 * P * Hkv * HeadDim * BytesPerElement
```

여기서:

- P: Prefix 길이
- Hkv: KV head 수
- HeadDim: Head dimension
- 2: K와 V
- BytesPerElement: INT8 기준 약 1 byte, scale 및 정렬 오버헤드 별도

전체 레이어의 Prefix KV 논리적 크기는 다음과 같아요.

```text
KV_prefix =
    Layers * 2 * P * Hkv * HeadDim * BytesPerElement
```

B개의 독립 체인이 각각 D개의 speculative token을 검증한다면, Prefix attention의 논리적 접근량은 대략 다음과 같아요.

```text
PrefixTraffic = B * D * KV_prefix
```

하나의 선형 체인과 비교할 때 추가 접근량은:

```text
ExtraPrefixTraffic = (B - 1) * D * KV_prefix
```

단, 이 값이 실제 DRAM 전송량과 동일한 것은 아니에요.

같은 Prefix KV가 GPU L2 캐시에 남아 있다면 여러 row에서 재사용될 수 있어요. 따라서 실제 crossover는 L2 hit 및 kernel scheduling까지 측정해야 해요.

## 2.3 현재 하드웨어에서 중요한 점

RTX 4090의 24GB VRAM보다 더 주목해야 하는 것은 KV의 레이어별 크기예요.

예를 들어 Hkv=4, HeadDim=128, P=32768, INT8이라면 한 레이어의 K/V 데이터는 약 32MiB예요. Hkv=8이면 약 64MiB예요.

실제 모델의 Hkv와 레이어 수는 GGUF 설정에서 확인해야 해요.

한 레이어의 KV가 L2 재사용 범위에 들어오는지, branch row가 실행되는 동안 캐시에 유지되는지가 중요해요.

그리고 주의할 점이 있어요.

**40.49GiB cudaHostRegister 수치는 Expert 가중치의 pinned RAM이지 KV Prefix가 아니에요.** 이 메모리를 KV Prefix의 중복 읽기 완충 공간으로 계산하면 안 돼요.

## 2.4 더 중요한 비용: MoE Expert routing

현재 구조에서는 Tree branch가 서로 다른 token을 생성하기 때문에 서로 다른 Expert를 활성화할 수 있어요.

24,576개 중 7,932개만 VRAM에 상주하는 상황에서 branch 수가 증가하면 다음 문제가 발생할 수 있어요.

- 활성 Expert 집합 증가
- CPU/RAM Expert 접근 증가
- RAM→GPU 데이터 전송 증가
- Expert Cache hit 감소
- Adaptive Tier eviction 증가

이 비용은 일반 Dense 모델보다 현재 엔진에서 특히 중요해요.

따라서 1단계에서는 branch별 KV read뿐 아니라 Expert reload bytes도 기록해야 해요.

## 2.5 Crossover 판정 방법

다음 세 구현을 비교하면 돼요.

| 방식 | Prefix 처리 | 구현 비용 |
|---|---|---|
| Linear speculation | 기존 한 경로 | 매우 낮음 |
| Multi-row branches | 독립 row에서 Prefix 반복 접근 | 낮음~중간 |
| Tree attention | 공통 Prefix KV tile 재사용 가능 | 높음 |

실제 비교식은 다음과 같이 생각하면 돼요.

```text
T_multi =
    T_draft_all_branches
  + T_verify_all_rows
  + T_prefix_redundancy
  + T_expert_transfer
```

```text
T_tree =
    T_draft_tree
  + T_tree_attention
  + T_mask_overhead
  + T_expert_transfer_tree
```

Tree kernel은 Prefix KV를 여러 query에 재사용할 가능성이 있지만, 각 query마다 attention 계산이 필요하므로 전체 attention 연산량을 없애는 것은 아니에요.

또한 기존 multi-row 구현도 L2를 통해 Prefix 데이터를 재사용할 수 있어요. 따라서 Tree kernel만 L2 재사용이 가능하다고 가정하면 안 돼요.

**판정: 1단계 multi-row prototype은 가치가 충분해요.** 다만 모든 node를 늘리는 full binary tree가 아니라 root top-2의 두 체인부터 시작하는 것을 권장해요.

---

# Q3. sm_89 Tree Attention 및 상태 관리의 함정

가장 위험한 부분은 Attention mask가 아니에요.

**MTP 상태와 KV 상태를 승인된 branch에 맞춰 일관되게 커밋하는 것이 핵심이에요.**

## 3.1 (a) KV rollback과 MTP chain 상태

현재 선형 구조는 대략 다음과 같아요.

```text
Committed prefix
      |
    Draft A
      |
    Draft B
      |
    Draft C
```

Tree에서는 부모의 상태를 복제해 자식을 생성해야 해요.

```text
Committed prefix
      |
      A
     / \
    B1  B2
    |   |
    C1  C2
```

각 node가 최소한 다음 정보를 가져야 해요.

```cpp
struct SpecNode {
    int parent_id;
    int token_id;
    int depth;

    int kv_slot;
    int target_state_slot;
    int mtp_state_slot;

    bool accepted;
};
```

이것은 구조 설계 예시이며 실제 Adamant 자료구조에 맞춰 조정해야 해요.

### 상태 관리 원칙

1. 부모 node의 Drafter 상태를 기준으로 자식 branch를 생성해요.
2. 각 자식은 독립적인 상태를 유지해요.
3. Target 검증 후 승인 경로를 결정해요.
4. 승인된 path의 KV slot만 commit해요.
5. 선택되지 않은 branch의 KV와 MTP 상태를 해제해요.
6. 다음 Drafter round는 선택된 leaf의 상태에서 이어가요.

특히 6번이 중요해요.

승인된 경로가 A→B2→C2라면 다음 드래프트의 기준은 반드시 C2의 상태여야 해요. 원래 선형 경로의 C1 상태를 이어가면 안 돼요.

만약 Target verification 과정에서 해당 leaf의 MTP에 필요한 hidden state를 얻지 못한다면, 승인 경로를 재실행해 상태를 재구성해야 해요. 다만 이것은 추가 비용이므로 사전에 측정해야 해요.

### KV 관리 방식

Tree에서는 물리적 KV slot 번호와 논리적 token 순서를 분리하는 것이 좋아요.

```text
logical token path: A -> B2 -> C2
physical KV slots:  10 -> 15 -> 18
```

승인 경로의 slot만 남기고 나머지는 해제하는 방식이에요.

기존처럼 단순히 KV 길이를 줄이는 방식만으로는 branch가 섞인 경우를 안전하게 처리하기 어려울 수 있어요.

## 3.2 (b) Suffix Drafter와 DraftPolicy

처음부터 MTP와 suffix를 혼합한 Tree를 만들면 안 돼요.

현재 DraftPolicy는 매 라운드 lookup과 MTP, window를 선택해요. Tree를 도입하면 선택 단위가 달라져요.

기존:

```text
Request
  -> DraftPolicy
  -> MTP or Suffix
  -> Linear draft
```

초기 Tree:

```text
Request
  -> DraftPolicy
  -> One drafter selected
  -> Tree candidates
```

첫 구현에서는 한 speculative round 안에서 drafter를 고정하세요.

- MTP round는 MTP branch만 생성.
- Suffix round는 suffix 후보만 생성.
- 승인 이후에만 다음 DraftPolicy 결정을 수행.

Suffix lookup이 여러 continuation 후보를 반환할 수 있다면 오히려 Tree에 더 자연스럽게 연결될 수 있어요.

반면 MTP는 branch prefix마다 Drafter 상태를 만들어야 하므로 비용이 더 커요.

Relaxed drafting도 초기 Tree 구현에서는 분리하는 게 좋아요. 먼저 strict greedy tree verification으로 parity를 확보한 다음 relaxed acceptance를 별도로 적용해야 해요.

Relaxed rule이 target argmax와 다른 token을 유지할 수 있다면 엄밀한 greedy parity와 같은 기준으로 평가하면 안 돼요.

## 3.3 (c) Batch × Tree 동시성

처음부터 batch와 tree를 동시에 구현하지 마세요.

권장 순서는 다음과 같아요.

```text
Stage A: Single request / Linear MTP

Stage B: Single request / Two branches

Stage C: Single request / Bounded tree

Stage D: Multiple requests / Linear verification

Stage E: Multiple requests / Bounded tree
```

Tree mask도 단순한 causal mask와 다르게 취급해야 해요.

같은 tree의 node는 자신의 ancestor와 committed prefix만 볼 수 있어요. 형제 node나 다른 branch의 token을 참조해서는 안 돼요.

독립적인 두 chain을 별도 row로 검증한다면 block-diagonal causal mask로 분리할 수 있지만, 공유된 tree를 하나의 attention 구조로 계산한다면 ancestor 기반 mask가 필요해요.

Batch와 Tree를 결합하면 총 node 수가 급격하게 증가해요.

```text
Total verification nodes =
    Sum(request별 speculative tree node 수)
```

따라서 전체 batch에 허용하는 최대 node budget이 필요해요.

또한 Tree는 Expert routing 다양성을 높이므로 batch size만 기준으로 메모리를 계획하면 안 돼요.

## 3.4 무엇부터 무너지기 쉬운가?

위험 순서로 정리하면 다음과 같아요.

1. MTP branch state 불일치: 승인 이후 잘못된 Drafter 상태를 이어받는 문제.
2. KV rollback 및 branch slot 수명 관리: 승인되지 않은 KV가 남거나 승인 KV가 사라지는 문제.
3. Tree verification 정확성: 형제 branch의 attention 누출 및 잘못된 승인 경로.
4. Expert Cache 압박: 추가 branch로 인한 Expert miss 및 reload 증가.
5. Suffix/DraftPolicy 상호작용: 서로 다른 drafter의 상태와 선택 정책 혼합.
6. Batch 동시성: node 수 폭증, 요청별 메모리 예산 및 스케줄링 문제.

따라서 커스텀 tree attention kernel부터 시작하면 안 돼요.

---

# Q4. 더 저렴한 대안 순위

Tree 전체를 구현하기 전에 다음 순서로 시도하는 것을 권장해요.

## 1위. Adaptive Spec Window 최적화

- 노력: 매우 낮음.
- 잠재 이득: 이미 실측된 워크로드별 차이를 활용할 수 있어요.

기존 측정:

| Workload | Spec 4 | Spec 8 | 더 빠른 설정 |
|---|---:|---:|---|
| Conv | 167.2 | 165.3 | 4 |
| Struct | 236.9 | 302.0 | 8 |
| Prose | 153.7 | 162.9 | 8 |

Struct는 spec 8이 spec 4보다 약 27.5% 빠르고, Prose는 약 6.0% 빠른 반면 Conv에서는 spec 4가 약 1.1% 빨라요.

이 결과만으로도 고정 window보다 workload-aware policy가 유리할 가능성이 있어요.

검증:
- DraftPolicy가 선택하는 window 기록.
- Context 및 acceptance rate별 최적 window 분석.
- 동일 fixture에서 adaptive policy와 고정 4/8 비교.
- E2E tok/s 및 P95 비교.

새 커널 없이 바로 실험할 수 있는 가장 저렴한 후보예요.

## 2위. MTP Root Top-2 / Two-chain

- 노력: 낮음~중간.
- 잠재 이득: 미지. Top-2 coverage에 따라 달라져요.

첫 위치에서만 top-2를 가져와 두 개의 linear chain을 생성하는 방식이에요.

```text
Prefix
  +-- Top1 -> chain 1
  +-- Top2 -> chain 2
```

매 위치에서 2개씩 확장하는 full binary tree보다 node 증가가 훨씬 작아요.

기존 다중 행 검증을 활용할 수 있다면 커스텀 CUDA 커널 없이 시작할 수 있어요.

다만 Drafter의 top-2 계산 비용과 branch별 상태 생성 비용을 측정해야 해요.

우선 측정할 지표는 다음이에요.

- Target argmax가 MTP Top-2에 들어가는 비율.
- 선택된 chain의 이후 승인 깊이.
- 두 chain의 전체 Draft 비용.
- 검증 row 수 대비 실제 commit 토큰.

## 3위. Suffix Drafter 기반 N-gram Tree

- 노력: 낮음~중간.
- 잠재 이득: 미지. 구조화된 텍스트에서 유리할 가능성이 있어요.

현재 suffix drafter가 이미 존재하므로 여러 suffix match에서 후보 continuation을 얻을 수 있는지 조사해요.

```text
Current suffix
    +-- Match A -> continuation A
    +-- Match B -> continuation B
    +-- Match C -> continuation C
```

MTP처럼 branch마다 새로운 neural draft를 생성하지 않아도 된다는 장점이 있어요.

다만 중복 continuation 제거, 후보 길이 제한, 실제 target coverage 확인이 필요해요.

Conv/Struct/Prose에서 각각 측정하세요.

## 4위. Relaxed Drafting 확장

- 노력: 낮음.
- 잠재 이득: 미지.

현재 이미 relaxed drafting이 존재해요. qfn_finish 로그에서 relaxed rule로 추가 유지된 draft 수를 수집하면 현재 기여도를 계산할 수 있어요.

확장 전 확인할 것은 다음이에요.

- strict acceptance 수.
- relaxed로 추가 유지된 수.
- relaxed 때문에 유지된 token의 후속 acceptance.
- 최종 tokens/round.
- `--quality` 변화.

Relaxed rule을 더 공격적으로 만들면 처리량이 올라갈 수 있지만 출력 품질과 greedy parity가 훼손될 수 있어요.

따라서 무조건 확장하지 말고 현재 relaxed contribution부터 측정하세요.

## 5위. Conditional Speculation 최적화

- 노력: 낮음~중간.
- 잠재 이득: 미지.

`conditional.cpp`가 이미 존재하므로 실제 요청의 예상 acceptance와 Draft 비용을 기준으로 speculation을 생략하거나 window를 줄이는 방법을 검토할 가치가 있어요.

특히 Conv에서 spec 8이 spec 4보다 느렸다는 결과와 연결해서 조사하면 좋아요.

Draft 비용이 높은데 승인 가능성이 낮은 요청에서 불필요한 speculation을 줄이면 순수 디코드 효율을 개선할 수 있어요.

---

# Q5. 7~11일 Tree Speculation 투자가 타당한가?

## 5.1 현재 실측으로 본 상황

현재 MTP는 이미 높은 효율을 내고 있어요.

No speculation 대비:

| Workload | No spec | 우수 설정 | 개선 |
|---|---:|---:|---:|
| Conv | 100.7 | 167.2 | 약 +66% |
| Struct | 104.2 | 302.0 | 약 +190% |
| Prose | 102.5 | 162.9 | 약 +59% |

또한 실서빙 MTP 수용률은 기존 측정 71.3%에서 untimed 적용 후 75.6%로 관측됐어요. 다만 두 측정은 통제된 동일 조건 비교가 아니므로 이 차이를 untimed 변경의 확정 효과라고 보기는 어려워요.

창 8에서 약 3.1 tokens/forward를 얻고 있다는 점도 중요해요.

이미 현재 MTP가 상당히 유효한 상태예요.

## 5.2 Tree의 실제 잠재 이득

수용률을 71%에서 85%로 개선할 경우 약 13%의 디코드 개선 가능성을 계산한 것은 참고할 만해요.

하지만 이 수치는 순수 산술 추정이에요.

실제 Tree에서는 다음 비용이 추가돼요.

- Top-2 계산.
- Branch별 Drafter 실행.
- 추가 Target 검증 node.
- Prefix KV 접근 증가.
- Expert routing 증가.
- KV branch 관리 및 rollback.
- Branch별 MTP state 유지.

따라서 수용률 +14pp가 실제 tok/s +13%를 보장하지 않아요.

특히 현재 4090 환경은 GPU Expert 상주 비율이 약 32.3%이므로, branch가 추가 Expert 전송을 일으킬 가능성을 무시할 수 없어요.

## 5.3 7~11일 전체 투자의 가치

제 판단은 다음과 같아요.

| 단계 | 투자 가치 | 결정 |
|---|---|---|
| 0단계 오라클 | 높음 | 진행 |
| Adaptive Window | 매우 높음 | 먼저 진행 |
| Root Top-2 | 높음 | 오라클 결과가 좋으면 진행 |
| Multi-row tree | 조건부 | 1단계 성능 개선 확인 후 진행 |
| Custom Tree Kernel | 현재 낮음 | 보류 |
| Batch × Tree | 현재 매우 낮음 | 보류 |

현재 수치만 보면 full tree를 개발하는 것보다 기존 MTP의 window 및 DraftPolicy를 최적화하는 편이 투자 대비 성능 개선 가능성이 높아요.

Phase 3 CPU 항목들도 실제 측정이 필요하지만, Tree의 복잡한 상태 관리와 커스텀 attention kernel보다는 저렴하게 검증할 수 있어요.

Serve 쪽도 동시 요청 처리량을 측정할 가치가 있어요. 다만 단일 요청의 decode tok/s와 여러 요청의 aggregate tok/s를 구분해야 해요. Batch 처리량이 목적이라면 Tree가 batch slot을 소비해 다른 요청의 지연을 늘릴 수도 있어요.

## 5.4 최종 실행 권고

제가 제안하는 실행 계획은 다음과 같아요.

### Stage 0 — Oracle 및 Trace

기간: 약 1일을 목표로 하되 측정 범위를 먼저 제한해요.

- 기존 요청 trace 수집.
- MTP branch별 top-2 생성.
- Target branch별 argmax 확인.
- Bonus 및 correction 반영.
- Expert miss와 KV 접근량 추정.
- 기존 linear 대비 유효 commit token 및 node 비용 비교.

Kill gate:
- Top-2 coverage 및 승인 깊이 개선이 5pp 미만.
- 또는 검증 node와 Draft 비용을 반영하면 순이득이 없는 경우.

위 조건이면 Tree 구현을 종료하고 Adaptive Window 및 기존 MTP 최적화로 이동해요.

### Stage 0.5 — 저비용 대안

- Conv/Struct/Prose별 adaptive window.
- Root Top-2 coverage.
- Suffix multi-candidate feasibility.
- Relaxed drafting contribution.
- Conditional speculation 현황.

여기서 성능 개선이 확보되면 full tree의 필요성이 낮아져요.

### Stage 1 — Multi-row Two-chain

기간: 기존 계획의 2~3일을 상한으로 생각해요.

- Root Top-2만 분기.
- 기존 다중 행 검증 경로 활용.
- branch별 MTP state 보존.
- 승인 경로만 KV commit.
- batch concurrency는 일단 단일 요청으로 제한.

Kill gate:
- Conv에서 E2E decode 개선이 5% 미만.
- 또는 다른 워크로드에서 회귀가 발생하고 DraftPolicy로 보완할 수 없는 경우.

### Stage 2 — Full Tree Attention

현재는 착수하지 않아요.

Stage 1의 multi-row 구현이 Prefix 접근 비용 때문에 느려지는 것이 Nsight 및 실제 벤치로 확인되어야 해요.

그때 공통 Prefix KV tile 재사용이 가능한 tree attention kernel을 설계해요.

sm_89/sm_86 경로만 지원하고 Blackwell 전용 구현은 가져오지 않아요.

### Stage 3 — DraftPolicy 및 Batch 통합

Stage 2가 실제로 이득을 보이는 경우에만 진행해요.

- Linear/Two-chain/Tree 선택 정책.
- MTP/Suffix 선택 정책.
- Branch node budget.
- 승인 경로의 MTP 상태 복원.
- Batch × Tree 스케줄링.

이 단계는 기존 7~11일 일정에 무조건 포함하지 않는 것이 좋아요.

---

# 최종 결론

**Tree speculation은 폐기할 후보가 아니지만, 지금 7~11일 전체를 투자할 후보도 아니에요.**

제가 선택할 접근은 명확해요.

1. 0단계 branch-aware oracle은 실행해요.
2. 동시에 Adaptive Window를 먼저 최적화해요. 이미 워크로드별로 1.1~27.5%의 spec 4/8 성능 차이가 실측됐어요.
3. Oracle에서 충분한 Top-2 coverage와 승인 깊이 개선이 확인되면 root top-2 two-chain을 구현해요.
4. 기존 multi-row 검증이 실제로 병목이라는 것을 측정한 다음에만 Tree attention kernel을 개발해요.
5. Batch × Tree 통합은 마지막이에요.

특히 이 엔진에서는 **Attention 계산량보다 branch 증가에 따른 Expert routing 및 Expert reload 비용이 Tree speculation의 성패를 좌우할 가능성**이 있어요.

따라서 0단계부터 Expert miss와 reload bytes를 반드시 추적해야 해요.

제 최종 추천은 **1일 오라클 실험은 승인, 2~3일 multi-row 프로토타입은 조건부 승인, 3~5일 커스텀 커널은 현재 보류**예요.

현재 달성한 MTP 성능을 훼손하지 않으면서 추가 5~10% 이상의 실측 개선을 얻을 가능성이 있을 때만 다음 단계로 넘어가는 것이 가장 합리적이에요.