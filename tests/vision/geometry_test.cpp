// tests/vision/geometry_test.cpp - the default geometry's bounds and the normalisation the processors use.
#include "basalt/vision/preprocess.hpp"

#include <cstdio>
#include <vector>

using namespace basalt::vision;

int main() {
    int failures = 0;
    // the default geometry is the Qwen3-VL processors' (65,536 to 16,777,216 pixels, here capped at 4096 tokens): a
    // picture under the minimum is scaled up to it (grids from transformers 5.26's Qwen2VLImageProcessor, 16-pixel patches)
    struct Small { int w, h, ow, oh; };
    const Small small[] = {{224, 224, 256, 256}, {67, 47, 320, 224}, {1000, 10, 2560, 32}, {640, 480, 640, 480}};
    for (const Small& c : small) {
        const Size got = fit_size(c.w, c.h, Geometry{});
        if (got.w != c.ow || got.h != c.oh) {
            std::fprintf(stderr, "FAIL fit_size %dx%d (default geometry): %dx%d, want %dx%d\n", c.w, c.h, got.w, got.h, c.ow, c.oh);
            ++failures;
        }
    }
    // the processor's fused rescale and normalise: (v - 127.5) / 127.5
    Image px{2, 1, {0, 128, 255, 255, 1, 127}};
    std::vector<float> planar;
    normalize_planar(px, planar);
    if (planar.size() != 6 || planar[0] != -1.0f || planar[1] != 1.0f || planar[2] != (128.0f - 127.5f) / 127.5f ||
        planar[3] != (1.0f - 127.5f) / 127.5f || planar[4] != 1.0f || planar[5] != (127.0f - 127.5f) / 127.5f) {
        std::fprintf(stderr, "FAIL normalize_planar: not (v - 127.5) / 127.5\n");
        ++failures;
    }
    return failures != 0;
}
