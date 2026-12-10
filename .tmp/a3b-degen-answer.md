BRIDGE-REQ:a3b-degen-rootcause — 원인 우선순위 및 최소 진단 순서
먼저 판단할 사항

현재 증거만으로 한 가지 원인을 확정할 수는 없지만, 저는 다음 세 가지를 우선 의심하겠습니다.

Q8_0 디코드 Expert grouped 경로의 수치 오류
K=8 Router의 출력 또는 후속 ID 버퍼의 stride 불일치
PLE n-gram 해시 또는 이전 토큰 이력 처리 오류

기존에 검증한 Prefill MMQ와 Q8 헤드 패리티는 좋은 진전이지만, 모델 전체의 정확성을 보장하지는 않습니다. 특히 Prefill과 Decode는 서로 다른 Expert 계산 경로를 사용하고, PLE는 행 크기가 맞더라도 해시와 행 선택이 틀리면 모델 입력을 크게 바꿀 수 있습니다.

또 하나 중요한 점은 acc=100%가 정답 품질을 증명하지 않는다는 것입니다. Spec=0에서도 같은 현상이 발생했다면 MTP 수용률과 무관하게 타깃 모델의 계산 경로를 조사해야 해요.

1. 원인 용의자 우선순위

먼저 커널 외부의 저비용 확인 사항을 분리하겠습니다.

0순위: Tokenizer / Chat Template / 입력 토큰 ID

커널을 의심하기 전에 확인할 가치가 있습니다.

토큰 ID 48이 실제로 !에 해당하더라도, 입력 토큰화나 Chat Template이 기준 모델과 다르면 잘못된 입력으로 추론하고 있을 수 있습니다.

특히 이번 팩은 기존 Qwen3.8 운영 환경에서 사용하던 엔진을 확장한 것이므로, 다음을 비교해야 합니다.

동일한 문자열의 토큰 ID 배열
BOS/EOS 및 대화 종료 토큰
Thinking 시작 및 종료 토큰
Chat Template이 만든 최종 입력 토큰 배열

가능하면 Chat Template을 통하지 않는 단순 텍스트 completion도 한 번 실행해 보세요.

이것은 재빌드 없이 확인할 수 있고, 결과에 따라 커널 조사 범위를 줄일 수 있습니다.

1순위: Q8_0 Decode Expert grouped 경로

가장 먼저 확인할 커널 후보입니다.

현재 확인된 사실은 다음과 같습니다.

팩의 routed Expert는 전부 Q8_0입니다.
dec_moe 디바이스 플래닝 경로는 포맷 미지원으로 비활성화됩니다.
따라서 최적화된 device-planned MoE tail이 아니라 일반적인 Expert 처리 경로를 사용합니다.
Prefill MMQ 패리티는 통과했지만 Decode grouped 패리티는 아직 검증되지 않았습니다.

여기서 중요한 구분이 있습니다.

device-planned MoE tail is off는 Expert 계산이 중단됐다는 뜻이 아닙니다. 해당 최적화 경로를 사용하지 않고 다른 경로로 처리한다는 뜻이에요.

따라서 정상적인 서빙이 진행되더라도 실제로 사용되는 Q8_0 Decode Expert 계산이 올바르다는 보장은 없습니다.

현재 추가한 다음 테스트가 중요합니다.

C++
check(8, 8, 2048, 512);

단순히 테스트가 통과하는 것뿐 아니라 다음을 확인해야 합니다.

검증	목적
gate/up Q8_0	2048 → 512
down Q8_0	512 → 2048
per-expert / grouped	같은 Expert 결과
k=8	실제 top-8 누적
중복 Expert ID 방지	grouping의 token/slot 인덱스
여러 token	출력 stride와 token offset
실제 팩의 weight	synthetic weight만으로 검증하지 않기

특히 grouped kernel이 사용하는 출력 버퍼의 stride와 token × K + expert_index 계산을 집중적으로 확인하세요.

Prefill MMQ 패리티가 통과했어도 Decode grouped 커널의 레이아웃 오류는 별개로 존재할 수 있습니다.

2순위: K=8 Router 및 ID 버퍼

이것은 routed id out of range 때문에 별도의 높은 우선순위를 줘야 합니다.

정상적인 Router라면 출력 ID는 반드시 다음 범위에 있어야 해요.

Router의 Softmax나 Sigmoid 계산 방식이 달라지면 선택되는 Expert와 weight는 달라질 수 있지만, 그것만으로 ID가 256 이상이 되지는 않습니다.

ID가 범위를 벗어난다면 다음을 의심해야 합니다.

K=8과 K=10 사이의 버퍼 stride 불일치
Router 출력 버퍼 크기와 후속 소비자의 인덱싱 불일치
비동기 doorbell 이후의 복사 순서 문제
초기화되지 않은 ID 또는 이전 window의 잔여 값
Expert plan 생성 시 잘못된 token/Expert index
잘못된 n_expert 또는 레이어별 geometry 전달

특히 K=8 포팅에서 모든 소비자가 동일한 stride를 사용하는지 확인해야 합니다.

예를 들어 Router가 다음처럼 쓰는 경우:

소비자도 정확히 같은 K로 접근해야 합니다. 어느 한쪽에서 token * 10 + i를 가정하면 다른 token의 값이 섞일 수 있습니다.

간헐적으로 나타났다가 엔진 재시작 후 재현되지 않았다는 사실은 비동기 상태나 초기화 문제 가능성도 높입니다.

3순위: PLE n-gram hash / token history

현재 검증에서 가장 중요한 누락 영역 중 하나입니다.

사용자가 확인한 것은 다음입니다.

PLE tensor row width 128
Q8_0 table의 shape
hd = tensor.shape[0]로 계산하는 동적 행 크기

이는 메모리 레이아웃의 기본적인 정합성을 확인한 것이지, 실제로 올바른 16개 PLE 행을 읽는지까지 확인한 것은 아닙니다.

공식 Qwen4 구현은 다음과 같은 구조를 사용합니다.

n-gram size 3
bigram 8 heads
trigram 8 heads
총 16개 hash head
3개의 layer multiplier
head별 vocabulary size와 offset
EOS 이전의 유효한 token history만 사용

특히 중요한 부분이 하나 있어요.

공식 구현은 ple_layer_index를 사용해 hash multiplier를 생성합니다. 이 값은 Transformer block 번호가 아니라 PLE 모듈의 ordinal index입니다. PLE 모듈이 하나뿐이라면 첫 모듈의 ordinal은 0입니다.

따라서 GGUF의 ple.layers=[1]을 읽을 때 다음 두 숫자를 혼동하지 않아야 합니다.

Transformer layer index: 1
첫 번째 PLE 모듈의 ordinal: 0

이 값이 다르면 PLE tensor의 크기가 완전히 맞더라도 다른 행을 읽게 됩니다.

공식 구현은 SplitMix64 기반으로 multiplier를 생성하고, token ID를 XOR 방식으로 결합한 뒤 head별 vocabulary 크기로 나머지 연산을 합니다. 
GitHub

재빌드 없이 확인할 수 있는 PLE hash 검사

아래 코드는 공식 구현에서 사용하는 multiplier 생성 방식을 독립적으로 계산합니다.

seed와 multiplier가 실제 팩 메타데이터에 별도 지정되어 있다면 그 값을 우선해야 합니다. 위의 1234는 공식 설정 기본값을 사용한 비교예요.

추가로 다음을 확인하세요.

이 검사는 재빌드 없이 가능합니다.

4순위: QSA indexer / Decode Attention

QSA 경로는 다음 이유로 여전히 유력합니다.

40개 레이어 중 10개가 QSA입니다.
Indexer query head 4, key head 1, dimension 128입니다.
압축 단위는 4 token입니다.
최대 선택 예산은 2048 token입니다.
현재 qsa_dec_attn_supported 실패 시 batch fallback을 사용합니다.

fallback이 있다는 사실은 기능 경로가 존재한다는 뜻이지, 이 A3B 형상에서 결과가 정확하다는 증거는 아닙니다.

특히 다음 형상의 parity가 필요합니다.

짧은 컨텍스트에서도 QSA 레이어 자체가 완전히 비활성화되는 것은 아니지만, 압축된 완전한 4-token block이 없으면 선택할 과거 block이 줄어듭니다.

이 특성을 이용하면 QSA selection 문제를 어느 정도 좁힐 수 있습니다.

5순위: GDN recurrence

native_gdn_step의 S=128 검사는 필요한 조건이지만 충분하지 않습니다.

이 팩은 다음 구조입니다.

따라서 다음을 별도로 확인해야 합니다.

key/value head 간 매핑
Q/K/V projection의 offset
convolution channel stride
state의 head별 offset
h_k=16, h_v=32에서의 recurrence 결과

GDN은 40개 레이어 중 30개에 해당하므로, 이 경로에 문제가 있으면 출력이 심하게 왜곡될 수 있습니다.

6순위: HC / GR

형상 자체는 맞습니다.

fused_gr_supported()까지 통과했으므로 우선순위는 낮춰도 됩니다.

다만 지원 여부는 계산 정확성의 완전한 증명이 아니에요. 실제로는 다음의 reference parity가 필요합니다.

HC input mix
GR injection weight
residual stream write
4개 stream의 normalization
FFN과 Attention 전후의 output
7순위: MRoPE / head dimension

여기서는 기존 의심을 조금 낮춰도 됩니다.

공식 Qwen4 설정도 다음을 사용합니다.

따라서 rotary dimension은 64입니다.

그리고 공식 MRoPE 섹션은 세 개의 값 [11,11,10]을 사용합니다. 합계가 32이며, 64차원 RoPE의 절반에 해당하는 주파수 인덱스를 나눕니다. 
Hugging Face
+1

팩의 [11,11,10,0]은 네 번째 축을 의미한다고 단정하면 안 됩니다. 공식 구현은 세 개의 position axis를 사용하고, section도 세 개입니다.

더욱이 텍스트 전용 입력에서는 세 position axis가 같은 위치 값을 사용하므로, 정상적인 text position 처리라면 MRoPE section 분배 차이가 주된 퇴행 원인이 될 가능성은 낮습니다.

이미지/비디오 입력에서는 이 분배가 중요하지만 현재 현상은 텍스트 생성이므로 우선순위를 낮추겠습니다.

2. 재빌드 없이 실행할 최소 실험 순서

먼저 결론부터 말하면, 제공된 플래그로 네 경로를 완전히 분리할 수는 없습니다.

영역	플래그로 분리 가능 여부	한계
MTP / Verify	가능	--spec 0으로 이미 상당 부분 배제
Expert tier	부분 가능	배치 위치와 저장 경로만 변경
PLE I/O	부분 가능	PLE 계산과 hash를 끄지는 못함
QSA	불가능	QSA 자체를 끄는 플래그 없음
GDN / HC / GR	불가능	계산 경로를 끄는 플래그 없음
실험 1. 입력과 Tokenizer 확인

가장 먼저 할 실험입니다.

동일한 프롬프트를 사용해 다음 두 조건을 비교하세요.

조건	입력
A	Chat Template을 거친 대화 요청
B	단순 text completion

공통 조건:

--degenerate-min, --degenerate-run은 이번 진단에서는 출력이 조기에 취소되지 않도록 조정해도 됩니다. 이것들은 모델의 logits를 교정하는 기능이 아니라 반복 출력 감지 및 종료 조건이기 때문이에요.

첫 생성 token ID와 tokenizer의 실제 문자열을 비교하세요.

이 단계에서 이미 token 48이 top-1으로 나오는지 확인하면 됩니다.

실험 2. PLE I/O 경로 A/B

현재 direct와 ram을 비교하세요.

한 번에 하나의 값만 변경합니다.

실험	PLE 설정
A	--ple-io direct
B	--ple-io ram
C	--ple-row-cache 0
D	--ple-inflight 1
E	지원되는 --ple-delay-us 값으로 지연 주입

모든 실험은 같은 프롬프트와 동일한 Expert profile을 사용합니다.

해석은 다음과 같습니다.

direct와 ram 결과가 다름: PLE storage/read 경로 의심
cache 0에서 결과가 달라짐: row cache 또는 주소 관리 의심
inflight 1에서 결과가 달라짐: 비동기 PLE read 또는 buffer lifetime 의심
delay를 넣었을 때 결과가 달라짐: race 가능성 상승

단, 이 실험들이 모두 동일하더라도 PLE hash 계산 자체가 맞다는 뜻은 아닙니다. 그래서 앞의 multiplier 독립 검사가 중요합니다.

실험 3. Expert tier 배치 변경

동일한 입력과 동일한 Expert weights를 유지하면서 profile을 변경하세요.

권장 비교:

실험 중 함께 기록할 값:

Expert가 어느 tier에서 계산되는지만 바꾸었는데 결과가 달라진다면 수학적 모델 구조보다는 저장·복사·주소·동기화 경로를 의심해야 합니다.

다만 Expert profile이 바뀌면 성능만 바뀌는 것이 정상입니다. 모델의 수치 결과는 같아야 합니다.

실험 4. QSA 선택 경로 축소

QSA를 끄는 플래그는 없습니다.

대신 입력 길이를 다음과 같이 바꿔 보세요.

압축 비율이 4이므로 1~3 token 입력은 완전한 압축 block이 없는 조건입니다.

이 조건에서도 같은 퇴행이 나타난다면 QSA의 과거 압축 block 선택 문제일 가능성은 낮아집니다.

다만 QSA의 현재 partial block 처리와 main attention 자체까지 배제되는 것은 아닙니다.

--max-context만 낮추는 것은 QSA를 끄는 실험이 아니므로 구분해야 해요.

이미 끝난 실험은 다시 하지 않아도 됩니다

다음 두 결과는 이미 충분히 유용합니다.

--spec 0에서도 !!! 반복: MTP가 유일한 원인일 가능성은 낮음
KV FP16 / INT8에서도 동일: KV 정밀도 변경만으로 해결될 가능성은 낮음

따라서 지금은 이 두 축을 다시 반복하기보다 PLE와 Expert 배치부터 조사하는 것이 효율적입니다.

3. routed id out of range와 Router weight 의미

이 부분은 공식 Qwen4 구현을 확인해 판단할 수 있습니다.

공식 Qwen4 Router는 다음 순서입니다.

즉 다음과 같습니다.

256개 Expert 전체를 대상으로 Softmax
상위 8개 Expert 선택
선택된 8개 weight 재정규화

공식 구현의 norm_topk_prob는 pack의 expert_weights_norm=true와 대응하는 의미입니다. 
GitHub
+1

여기서 혼동하면 안 되는 것이 두 종류의 sigmoid입니다.

output_gate_type="sigmoid": GDN의 output gate 활성화 함수
shared_expert_gate: Shared Expert 출력을 조절하는 sigmoid gate

이것은 routed Expert Router의 sigmoid를 의미하지 않습니다. 공식 Qwen4 Router는 Softmax 기반입니다. 
GitHub
+1

따라서 현재 Adamant의 Router가 다음을 구현하는지 비교하세요.

Sigmoid와 Softmax 차이가 !!!를 만들 수 있나?

가중치 계산이 틀리면 가능합니다.

선택된 Expert의 ID가 같더라도 weight가 다르면 Expert output의 합이 달라지고, 이후 residual stream에 영향을 줄 수 있어요.

다만 Sigmoid와 Softmax는 단조 증가 변환이므로 이 둘의 차이만으로 정상 범위 밖의 Expert ID가 생성되지는 않습니다.

따라서 다음 두 현상은 분리해서 봐야 해요.

현상	가능성이 높은 원인
Expert ID는 정상인데 weight가 reference와 다름	Router normalization / score 계산
Expert ID가 256 이상이거나 음수	buffer stride / 초기화 / 메모리 손상 / 잘못된 index

routed id out of range가 재발하면 이 지점은 다음 재빌드 단계에서 꼭 계측해야 합니다.

Router kernel 직후부터 잘못됐다면 Router 또는 K=8 출력 버퍼를 조사하고, Router에서는 정상인데 Host 이후 잘못됐다면 doorbell과 plan 전달 경로를 조사하면 됩니다.

이것이 가장 직접적인 원인 분리 방법입니다.

4. Head dimension과 RoPE / QSA parity 테스트

공식 Qwen4 구현에서 확인되는 조건은 다음과 같습니다.

이는 사용자가 제공한 팩 지오메트리와 일치합니다. 24 heads가 필요한 구조가 아닙니다. 
Hugging Face
+1

최소 parity 테스트

저라면 다음 테스트 두 개를 추가하겠습니다.

A. MRoPE 주파수 parity

비교 대상:

특히 다음을 확인하세요.

64차원 중 첫 64개만 RoPE 적용
나머지 192차원은 그대로 유지
세 섹션의 주파수 구성
네 번째 0 항목을 실제 section으로 처리하지 않음

공식 구현은 3축 위치 ID를 받고, 각 section에 따라 주파수를 재조합합니다. 따라서 GGUF의 0 padding이 네 번째 축으로 잘못 들어가면 안 됩니다. 
GitHub

B. QSA indexer 및 Attention parity

다음 입력 길이를 사용하세요.

비교 항목:

QSA query projection
key compression
group별 score
top-k 선택 index
partial tail
attention output

특히 4 token 경계는 반드시 포함해야 합니다. 압축된 key block이 생성되는 경계이기 때문이에요.

메모리 타일도 다음 런타임 shape에 맞춰 검증하세요.

Shared-memory byte 수와 thread indexing이 이 shape에서 유효한지 확인하면 됩니다.

5. 가장 결정적인 비교: 256-token CPU Reference

여기서는 한 가지 수정할 점이 있어요.

자유 실행 Greedy 256-token 결과를 CPU Reference와 비교하는 것보다, Teacher-forced 256-token 입력에서 매 위치의 logits를 비교하는 것이 훨씬 정확합니다.

자유 실행에서는 첫 token 하나만 다르게 나와도 이후의 입력 prefix가 달라집니다. 그다음 255개 토큰의 결과는 서로 다른 입력을 처리한 결과이므로 커널 차이를 분리하기 어렵습니다.

추천 절차

동일한 tokenizer로 256-token 고정 입력을 만듭니다.

그다음 Adamant GPU 경로와 Reference 경로에서 같은 token sequence를 처리합니다.

위치별로 다음을 수집합니다.

지표	의미
Top-1 agreement	가장 높은 logit token의 동일성
Mean KL	전체 vocab 분포 차이
P95 KL	특정 위치의 큰 오차
PPL	정답 token 예측 손실
First divergence position	처음 분포가 달라지는 위치

basalt-bench --quality의 PPL/KLD 평가를 이 용도로 활용하는 것이 적절합니다.

가능하면 Reference는 다음 순서로 준비하세요.

같은 양자화 팩을 사용하는 독립 CPU Reference
같은 원본 checkpoint의 BF16 Reference

첫 번째는 커널 및 데이터 경로 차이를 줄이는 데 좋고, 두 번째는 양자화까지 포함한 품질을 평가하는 데 좋습니다.

다만 KO-Gate-Q8_0이 별도의 fine-tune 또는 weight 수정본이라면 vanilla Qwen4 BF16을 정답 기준으로 사용하면 안 됩니다. 반드시 그 팩의 원본 checkpoint를 기준으로 해야 합니다.

256-token 자유 실행 Greedy 테스트도 별도로 유지하되, 이것은 퇴행 재현용으로 사용하세요. 수치 정확성의 주 판정은 Teacher-forced logits 비교가 맞습니다.

6. 지금 당장 할 최소 작업 순서

재빌드 없이 가장 빨리 원인을 좁히려면 다음 순서가 좋습니다.

순서	실험	결과 해석
1	tokenizer / Chat Template 입력 ID 비교	입력 문제 배제
2	PLE multiplier 독립 계산 및 메타 비교	hash 구성 정합성
3	PLE direct ↔ RAM A/B	PLE I/O 및 비동기 문제
4	PLE cache 0 / inflight 1 A/B	row cache 및 동시성 문제
5	Expert profile / mmap A/B	Expert tier 저장·복사 문제
6	1~3 token vs 4~8 token 입력	QSA 완전 압축 block 선택 영향
7	basalt-bench --quality	Reference logits와 차이 확인

이 순서에서 2번은 특히 중요합니다. PLE는 이미 table row 크기를 검증했지만, hash multiplier 생성과 PLE ordinal 정합성은 별개의 문제이기 때문입니다.

마지막으로, 현재 제공된 --spec, --kv, --ple-io, --expert-profile만으로 PLE 계산이나 QSA 계산을 완전히 끄는 방법은 없습니다. 그러므로 no-rebuild 실험은 원인 후보를 좁히는 단계이고, 최종 확정에는 커널별 parity 또는 layer별 중간 결과 비교가 필요합니다.

최종 우선순위

현재 증거 기준으로는 Q8_0 Decode Expert → K=8 Router/ID stride → PLE hash/history → QSA → GDN → HC/GR 순서로 조사하겠습니다.

routed id out of range는 Router weight의 sigmoid/softmax 문제로 설명할 수 없습니다. 그 현상은 K=8 버퍼 계약 또는 메모리 전달 경로를 별도로 조사해야 해요.

반면 !!! 반복은 PLE, Expert, Router weight, Attention, GDN 어느 단계에서도 발생할 수 있습니다. 따라서 첫 번째 목표는 출력 문자열만 비교하는 것이 아니라, 첫 생성 token의 top logits와 고정 입력 256개 위치의 분포를 기준 모델과 비교하는 것입니다.

BRIDGE-BLOCK:7a888fac

BRIDGE-END:7a888fac