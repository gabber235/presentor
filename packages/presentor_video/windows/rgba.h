#pragma once

#include <cstddef>
#include <cstdint>

#if defined(_M_X64) || defined(__SSE2__)
#include <emmintrin.h>
#endif

inline void CopyOpaqueRgba(const uint8_t* src, uint8_t* dst, size_t count) {
#if defined(_M_X64) || defined(__SSE2__)
  const auto green = _mm_set1_epi32(0x0000ff00);
  const auto blue = _mm_set1_epi32(0x000000ff);
  const auto alpha = _mm_slli_epi32(blue, 24);
  while (count >= 4) {
    const auto pixels = _mm_loadu_si128(reinterpret_cast<const __m128i*>(src));
    const auto r = _mm_and_si128(_mm_srli_epi32(pixels, 16), blue);
    const auto b = _mm_slli_epi32(_mm_and_si128(pixels, blue), 16);
    const auto ag = _mm_or_si128(_mm_and_si128(pixels, green), alpha);
    _mm_storeu_si128(reinterpret_cast<__m128i*>(dst),
                     _mm_or_si128(ag, _mm_or_si128(r, b)));
    src += 16;
    dst += 16;
    count -= 4;
  }
#endif
  for (size_t i = 0; i < count; ++i) {
    dst[0] = src[2];
    dst[1] = src[1];
    dst[2] = src[0];
    dst[3] = 255;
    src += 4;
    dst += 4;
  }
}
