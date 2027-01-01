#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;
uniform vec2 uDots;
uniform float uFar;
uniform float uDepth;
uniform sampler2D uPicture;
uniform sampler2D uAway;

out vec4 fragColor;

float nearer(vec2 uv) {
  vec3 parts = texture(uAway, uv).rgb;
  float share = dot(parts, vec3(65536.0, 256.0, 1.0)) * 255.0 / 16777215.0;
  return share * uFar < uDepth ? 1.0 : 0.0;
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  vec4 color = texture(uPicture, uv);
  vec2 dot_size = 1.0 / uDots;
  float most = 0.0;
  float sum = 0.0;
  for (int y = -1; y <= 1; y++) {
    for (int x = -1; x <= 1; x++) {
      float near = nearer(uv + vec2(float(x), float(y)) * dot_size);
      most = max(most, near);
      sum += near * (x == 0 ? 2.0 : 1.0) * (y == 0 ? 2.0 : 1.0);
    }
  }
  fragColor = color * (color.a < 0.999 ? most : sum / 16.0);
}
