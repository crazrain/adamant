// src/models/qwen4exp/prefill/gdn_chunked.cu - the prompt path's gated delta rule (gdn_recurrence in
// include/basalt/models/qwen4exp/prefill/kernels.hpp), in chunks of 16 tokens on the tensor cores.
// Per chunk and value head, gdn_prepare_kernel builds the L2-normalized BF16 q/k packet, the within-chunk solve
// (I + L)^-1 diag(beta), the decayed q.k products and the cumulative decays; gdn_chunk_kernel then carries the FP32
// state across the chunks: prediction K S and history Q S (TF32 / BF16 MMA), the residual through the solve, the
// output, and S = decay S + K^T diag(suffix) Delta.
// Adapted from Infernix (Ian Ranson and contributors), src/ops/linear_attention/gated_delta_net/chunked/,
// Apache-2.0: see THIRD_PARTY_LICENSES.
#include "basalt/models/qwen4exp/prefill/kernels.hpp"

#include <cuda_bf16.h>
#include <cuda_runtime.h>

#include <atomic>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include "basalt/log.hpp"

#include "basalt/models/qwen4exp/shape.hpp"

namespace basalt::prefill {
using models::qwen4exp::kFlash;
using models::qwen4exp::kMoe;
using models::qwen4exp::kMoeShape;
using models::qwen4exp::kA3b;
using models::qwen4exp::kA3bShape;
using models::qwen4exp::kShapeCount;
using models::qwen4exp::shape_index;
static_assert(kShapeCount == 3, "each shape has its own copy of this file's code below and a case in each entry point");

// the recurrence, once for each shape: Flash-Next's copy is the code it always had, the others have their own head and channel counts
#define Q4_NS prefill_flash
#define Q4_SHAPE kFlash
#include "gdn_chunked_body.inc"
#undef Q4_NS
#undef Q4_SHAPE

#define Q4_NS prefill_moe
#define Q4_SHAPE kMoe
#include "gdn_chunked_body.inc"
#undef Q4_NS
#undef Q4_SHAPE

#define Q4_NS prefill_a3b
#define Q4_SHAPE kA3b
#include "gdn_chunked_body.inc"
#undef Q4_NS
#undef Q4_SHAPE

// the entry points, to the active shape's copy
uint64_t gdn_work_bytes(int64_t T) {
    switch (shape_index()) {
        case kMoeShape: return prefill_moe::gdn_work_bytes(T);
        case kA3bShape: return prefill_a3b::gdn_work_bytes(T);
        default: return prefill_flash::gdn_work_bytes(T);
    }
}
void gdn_recurrence(float* state, const float* h, const float* gate, const float* beta, const float* z, const float* gamma, float eps, void* work, float* y, uint16_t* y16, int64_t T, void* stream, bool silu) {
    switch (shape_index()) {
        case kMoeShape: prefill_moe::gdn_recurrence(state, h, gate, beta, z, gamma, eps, work, y, y16, T, stream, silu); break;
        case kA3bShape: prefill_a3b::gdn_recurrence(state, h, gate, beta, z, gamma, eps, work, y, y16, T, stream, silu); break;
        default: prefill_flash::gdn_recurrence(state, h, gate, beta, z, gamma, eps, work, y, y16, T, stream, silu); break;
    }
}

}  // namespace basalt::prefill
