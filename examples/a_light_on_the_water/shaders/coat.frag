#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec4 uSize;      // the picture in its own pixels, exposure, how much of all is there
uniform vec4 uEye;       // place of the lens in the plane
uniform vec4 uSun;       // direction, strength of its mirror image
uniform vec4 uUp;        // direction away from the sea
uniform vec4 uTint;      // how much of the light in the picture is there now
uniform vec4 uZenith;    // colours of what the paint mirrors
uniform vec4 uHorizon;
uniform vec4 uSea;
uniform vec4 uSunTint;
uniform vec4 uLow;       // the box all places lie in
uniform vec4 uSpan;
uniform sampler2D uPicture;
uniform sampler2D uWays;
uniform sampler2D uPlaces;

out vec4 fragColor;

vec3 film(vec3 light) {
  return pow(1.0 - exp(-max(light, 0.0) * uSize.z), vec3(1.0 / 2.2));
}

void main() {
  vec2 at = FlutterFragCoord().xy / uSize.xy;
  vec4 found = texture(uPicture, at);
  float cover = max(found.a, 0.001);
  vec3 light = -log(max(1.0 - pow(found.rgb / cover, vec3(2.2)), 0.004)) / uSize.z * uTint.rgb;

  vec3 bent = texture(uWays, at).xyz * 2.0 - 1.0;
  float gloss = clamp(length(bent), 0.02, 1.0);
  vec3 normal = normalize(bent);
  vec3 toEye = normalize(uEye.xyz - uLow.xyz - texture(uPlaces, at).xyz * uSpan.xyz);
  float glass = 1.0 - step(0.5, found.a);
  float facing = dot(normal, toEye);
  normal = mix(normal, normal * sign(facing), glass);
  facing = clamp(mix(facing, abs(facing), glass), 0.0, 1.0);

  vec3 mirror = reflect(-toEye, normal);
  float high = dot(mirror, uUp.xyz);
  vec3 air = mix(uHorizon.rgb, uZenith.rgb, 1.0 - exp(-max(high, 0.0) * 3.4));
  vec3 water = mix(uSea.rgb, uHorizon.rgb * 0.55, pow(1.0 - clamp(-high, 0.0, 1.0), 6.0));
  vec3 around = mix(water, air, smoothstep(-0.05, 0.07, high));
  float near = max(dot(mirror, uSun.xyz), 0.0);
  float spread = mix(1.0, 0.12, glass);
  float blaze = mix(5.0 * pow(near, 420.0), 6.0 * pow(near, 2600.0), glass) + spread * (0.50 * pow(near, 60.0) + 0.05 * pow(near, 9.0));
  float graze = pow(1.0 - facing, 5.0);
  float share = (0.045 + 0.60 * graze) * gloss;

  vec3 shine = share * around + (0.35 + graze) * gloss * gloss * blaze * uSun.w * uSunTint.rgb;
  vec3 solid = film(light * (1.0 - share) + shine);
  vec3 pane = found.rgb + film(shine);
  float dense = clamp(found.a + max(max(pane.r, pane.g), pane.b) * 0.85, 0.0, 1.0);
  fragColor = mix(vec4(solid, 1.0), vec4(min(pane, vec3(dense)), dense), glass) * uSize.w;
}
