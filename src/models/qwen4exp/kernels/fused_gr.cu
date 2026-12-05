// src/models/qwen4exp/kernels/fused_gr.cu - see include/basalt/models/qwen4exp/kernels/fused_gr.hpp.
#include "basalt/models/qwen4exp/kernels/fused_gr.hpp"
#include "basalt/kernels/bf16_bits.hpp"
#include "basalt/kernels/pdl.hpp"
#include "basalt/models/qwen4exp/kernels/verify_kernels.hpp"
#include "smem_opt_in.cuh"

#include <cuda_runtime.h>

#include <atomic>
#include <mutex>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>
#include <string>
#include <vector>
#include "basalt/log.hpp"

#include "basalt/models/qwen4exp/shape.hpp"

namespace basalt::kernels {
using models::qwen4exp::kFlash;
using models::qwen4exp::kMoe;

// the copy whose compile-time constants match the active shape: N (n_embd)
inline bool q4_wide() { return models::qwen4exp::active_shape().embd != 2560; }

// the code once for each shape: Flash-Next's copy is the code it always had, the 2048-wide shape's has its own widths
// the entry points, declared before the body so the body can reach its own copy
namespace q4_flash {
bool fused_gr_supported(int64_t n_embd, int64_t hc, int64_t hc_lr);
void fused_gr_read(const FusedGrArgs& a, void* stream);
void fused_gr_read_multi(const FusedGrArgs* a, int n_tok, float* xn_scratch, void* stream, unsigned long long* stamp_buf,
                         int stamp_i0);
void fused_gr_check();
int fused_gr_variant();
}

#define Q4_NS q4_flash
#define Q4_SHAPE kFlash
#include "fused_gr_body.inc"
#undef Q4_NS
#undef Q4_SHAPE

// the entry points, declared before the body so the body can reach its own copy
namespace q4_moe {
bool fused_gr_supported(int64_t n_embd, int64_t hc, int64_t hc_lr);
void fused_gr_read(const FusedGrArgs& a, void* stream);
void fused_gr_read_multi(const FusedGrArgs* a, int n_tok, float* xn_scratch, void* stream, unsigned long long* stamp_buf,
                         int stamp_i0);
void fused_gr_check();
int fused_gr_variant();
}

#define Q4_NS q4_moe
#define Q4_SHAPE kMoe
#include "fused_gr_body.inc"
#undef Q4_NS
#undef Q4_SHAPE

// the entry points, to the active shape's copy
bool fused_gr_supported(int64_t n_embd, int64_t hc, int64_t hc_lr) {
    return !q4_wide() ? q4_flash::fused_gr_supported(n_embd, hc, hc_lr) : q4_moe::fused_gr_supported(n_embd, hc, hc_lr);
}

void fused_gr_read(const FusedGrArgs& a, void* stream) {
    !q4_wide() ? q4_flash::fused_gr_read(a, stream) : q4_moe::fused_gr_read(a, stream);
}

void fused_gr_read_multi(const FusedGrArgs* a, int n_tok, float* xn_scratch, void* stream, unsigned long long* stamp_buf,
                         int stamp_i0) {
    !q4_wide() ? q4_flash::fused_gr_read_multi(a, n_tok, xn_scratch, stream, stamp_buf, stamp_i0) : q4_moe::fused_gr_read_multi(a, n_tok, xn_scratch, stream, stamp_buf, stamp_i0);
}

void fused_gr_check() {
    !q4_wide() ? q4_flash::fused_gr_check() : q4_moe::fused_gr_check();
}

int fused_gr_variant() {
    return !q4_wide() ? q4_flash::fused_gr_variant() : q4_moe::fused_gr_variant();
}

}  // namespace basalt::kernels
