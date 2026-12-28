#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;      // the picture, in its own pixels
uniform vec2 uShade;     // which shade lies over it, of how many
uniform vec2 uShown;     // how much of the picture is there, how much of the shade
uniform float uSolid;    // 0 for something that only shines, such as glass
uniform sampler2D uPicture;
uniform sampler2D uShades;

out vec4 fragColor;

vec3 shade(vec2 at, float row) {
  float high = clamp(at.y, 0.002, 0.998);
  return texture(uShades, vec2(at.x, (row + high) / uShade.y)).rgb;
}

void main() {
  vec2 at = FlutterFragCoord().xy / uSize;
  vec4 color = texture(uPicture, at);
  float row = floor(uShade.x);
  vec3 dim = mix(shade(at, row), shade(at, min(row + 1.0, uShade.y - 1.0)), uShade.x - row);
  dim = mix(vec3(1.0), dim, uShown.y);
  fragColor = vec4(color.rgb * dim, color.a * uSolid) * uShown.x;
}
