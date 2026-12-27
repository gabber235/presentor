#include "../windows/rgba.h"

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <vector>

int main() {
  for (size_t width : {1, 2, 3, 4, 5, 641, 1920, 3840}) {
    const size_t height = (width * 9 + 15) / 16;
    const size_t row = width * 4;
    std::vector<uint8_t> in(row * height + 1), out(row * height + 1);
    for (size_t i = 0; i < in.size(); ++i) in[i] = static_cast<uint8_t>(i % 251);
    std::vector<double> times;
    for (int i = 0; i < 40; ++i) {
      const auto start = std::chrono::steady_clock::now();
      for (size_t y = 0; y < height; ++y) {
        const size_t offset = 1 + y * row;
        CopyOpaqueRgba(in.data() + offset, out.data() + offset, width);
      }
      const auto elapsed = std::chrono::steady_clock::now() - start;
      times.push_back(std::chrono::duration<double, std::milli>(elapsed).count());
    }
    for (size_t i = 1; i < in.size(); i += 4) {
      if (out[i] != in[i + 2] || out[i + 1] != in[i + 1] ||
          out[i + 2] != in[i] || out[i + 3] != 255) {
        std::fprintf(stderr, "Incorrect RGBA at byte %zu of width %zu\n", i, width);
        return 1;
      }
    }
    std::sort(times.begin(), times.end());
    std::printf("%zux%zu median %.2f ms\n", width, height, times[times.size() / 2]);
  }
}
