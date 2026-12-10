// src/models/qwen4exp/kernels/qsa_dec_fused.cu - see include/basalt/models/qwen4exp/kernels/qsa_dec_fused.hpp.
//
// Built with --use_fast_math like native_qsa.cu, native_rope.cu and native_qsa_indexer.cu, whose expressions this
// repeats; the INT8 append (kv_q8.cu, built without it) uses explicit IEEE instructions.
#include "basalt/models/qwen4exp/kernels/qsa_dec_fused.hpp"
#include "basalt/models/qwen4exp/kernels/qsa_seg.hpp"
#include "basalt/kernels/pdl.hpp"
#include "basalt/kernels/f16_bits.hpp"
#include "basalt/models/qwen4exp/kernels/kv_q8.hpp"
#include "basalt/models/qwen4exp/kernels/mrope.hpp"

#include <cuda_fp16.h>
#include <cuda_runtime.h>

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include "basalt/log.hpp"

#include "basalt/models/qwen4exp/shape.hpp"

namespace basalt::kernels {
using models::qwen4exp::kFlash;
using models::qwen4exp::kMoe;
using models::qwen4exp::kA3b;
using models::qwen4exp::kShapeCount;
using models::qwen4exp::shape_index;

static_assert(kShapeCount == 3, "each shape runs a copy of this file's code below (its own or one of the same width) and has a case in each entry point");

static_assert(kA3b.idx_dim == kFlash.idx_dim, "the copy kA3bShape dispatches to has its indexer width");

// the copy whose compile-time constants match the active shape: the indexer head width
inline bool q4_wide() { return models::qwen4exp::active_shape().idx_dim == 256; }

// the code once for each shape: Flash-Next's copy is the code it always had, the 2048-wide shapes' have their own widths
// the entry points, declared before the body so the body can reach its own copy
namespace q4_flash {
bool qsa_dec_fused_supported(const QsaShapes& s);
void qsa_dec_kv_post(const QsaDecKvPost& a, int n, const QsaShapes& s, const RopeScaling& scaling, void* stream);
void qsa_dec_q_post(const QsaDecQPost& a, int n, const QsaShapes& s, const RopeScaling& scaling, void* stream);
void qsa_dec_kv_post_seg(const QsaDecKvPost& a, const QsaSegTable& t, int n, const QsaShapes& s,
                         const RopeScaling& scaling, void* stream);
}

#define Q4_NS q4_flash
#define Q4_SHAPE kFlash
#include "qsa_dec_fused_body.inc"
#undef Q4_NS
#undef Q4_SHAPE

// the entry points, declared before the body so the body can reach its own copy
namespace q4_moe {
bool qsa_dec_fused_supported(const QsaShapes& s);
void qsa_dec_kv_post(const QsaDecKvPost& a, int n, const QsaShapes& s, const RopeScaling& scaling, void* stream);
void qsa_dec_q_post(const QsaDecQPost& a, int n, const QsaShapes& s, const RopeScaling& scaling, void* stream);
void qsa_dec_kv_post_seg(const QsaDecKvPost& a, const QsaSegTable& t, int n, const QsaShapes& s,
                         const RopeScaling& scaling, void* stream);
}

#define Q4_NS q4_moe
#define Q4_SHAPE kMoe
#include "qsa_dec_fused_body.inc"
#undef Q4_NS
#undef Q4_SHAPE

// the entry points, to the active shape's copy
bool qsa_dec_fused_supported(const QsaShapes& s) {
    return !q4_wide() ? q4_flash::qsa_dec_fused_supported(s) : q4_moe::qsa_dec_fused_supported(s);
}

void qsa_dec_kv_post(const QsaDecKvPost& a, int n, const QsaShapes& s, const RopeScaling& scaling, void* stream) {
    !q4_wide() ? q4_flash::qsa_dec_kv_post(a, n, s, scaling, stream) : q4_moe::qsa_dec_kv_post(a, n, s, scaling, stream);
}

void qsa_dec_q_post(const QsaDecQPost& a, int n, const QsaShapes& s, const RopeScaling& scaling, void* stream) {
    !q4_wide() ? q4_flash::qsa_dec_q_post(a, n, s, scaling, stream) : q4_moe::qsa_dec_q_post(a, n, s, scaling, stream);
}

void qsa_dec_kv_post_seg(const QsaDecKvPost& a, const QsaSegTable& t, int n, const QsaShapes& s,
                         const RopeScaling& scaling, void* stream) {
    !q4_wide() ? q4_flash::qsa_dec_kv_post_seg(a, t, n, s, scaling, stream) : q4_moe::qsa_dec_kv_post_seg(a, t, n, s, scaling, stream);
}

}  // namespace basalt::kernels
