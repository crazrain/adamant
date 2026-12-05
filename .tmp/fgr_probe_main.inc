// appended by the probe: one TU, three copies, print what each copy accepts.
#include <cstdio>
int main() {
    using namespace basalt::kernels;
    for (int i = 0; i < 3; ++i) {
        basalt::models::qwen4exp::active_shape_index_ref() = i;
        std::printf("shape %d | dispatcher: 2048/256 %d 2048/320 %d 2560/320 %d | copies: a3b 2048/256 %d, moe 2048/320 %d, flash 2560/320 %d\n",
                    i, (int) fused_gr_supported(2048, 4, 256), (int) fused_gr_supported(2048, 4, 320),
                    (int) fused_gr_supported(2560, 4, 320), (int) q4_a3b::fused_gr_supported(2048, 4, 256),
                    (int) q4_moe::fused_gr_supported(2048, 4, 320), (int) q4_flash::fused_gr_supported(2560, 4, 320));
    }
    return 0;
}
