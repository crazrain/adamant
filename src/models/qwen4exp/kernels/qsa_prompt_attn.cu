// src/models/qwen4exp/kernels/qsa_prompt_attn.cu - see include/basalt/models/qwen4exp/kernels/qsa_prompt_attn.hpp.
#include <cstdlib>
#include <cstring>
#include "basalt/models/qwen4exp/kernels/qsa_prompt_attn.hpp"
#include "basalt/models/qwen4exp/kernels/kv_q8.hpp"
#include "basalt/models/qwen4exp/kernels/kv_q4.hpp"

#include <cuda_fp16.h>
#include <cuda_runtime.h>
#include <atomic>
#include <cmath>

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <type_traits>
#include "basalt/log.hpp"

#include "basalt/models/qwen4exp/shape.hpp"

namespace basalt::kernels {
using models::qwen4exp::kFlash;
using models::qwen4exp::kMoe;
using models::qwen4exp::kA3b;
using models::qwen4exp::kShapeCount;
using models::qwen4exp::shape_index;

static_assert(kShapeCount == 3, "each shape runs a copy of this file's code below (its own or one of the same width) and has a case in each entry point");

static_assert(kA3b.heads == kMoe.heads, "the copy kA3bShape dispatches to has its query heads");

// the copy whose compile-time constants match the shape the call carries: query heads per KV head
inline bool q4_wide(const QsaShapes& s) { return s.n_head != 24; }

// the code once for each shape: Flash-Next's copy is the code it always had, the 2048-wide shapes' have their own widths
// the entry points, declared before the body so the body can reach its own copy
namespace q4_flash {
bool qsa_prompt_attn_batch(const float* q, const QsaAttnPools& pools, const int32_t* ids, const int32_t* steps,
                           int64_t cap, const QsaShapes& s, float* attn, int64_t n_q, void* stream);
}

#define Q4_NS q4_flash
#define Q4_SHAPE kFlash
#include "qsa_prompt_attn_body.inc"
#undef Q4_NS
#undef Q4_SHAPE

// the entry points, declared before the body so the body can reach its own copy
namespace q4_moe {
bool qsa_prompt_attn_batch(const float* q, const QsaAttnPools& pools, const int32_t* ids, const int32_t* steps,
                           int64_t cap, const QsaShapes& s, float* attn, int64_t n_q, void* stream);
}

#define Q4_NS q4_moe
#define Q4_SHAPE kMoe
#include "qsa_prompt_attn_body.inc"
#undef Q4_NS
#undef Q4_SHAPE

// the entry points, to the copy the call's shape picks
bool qsa_prompt_attn_batch(const float* q, const QsaAttnPools& pools, const int32_t* ids, const int32_t* steps,
                           int64_t cap, const QsaShapes& s, float* attn, int64_t n_q, void* stream) {
    return !q4_wide(s) ? q4_flash::qsa_prompt_attn_batch(q, pools, ids, steps, cap, s, attn, n_q, stream) : q4_moe::qsa_prompt_attn_batch(q, pools, ids, steps, cap, s, attn, n_q, stream);
}

}  // namespace basalt::kernels
