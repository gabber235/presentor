#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec4 uRight;     // direction, focal length in canvas pixels
uniform vec4 uUp;        // direction, seconds
uniform vec4 uAhead;     // direction, how much of the sea is a chart
uniform vec4 uEye;       // place, distance at which haze takes over
uniform vec4 uSun;       // direction, strength
uniform vec4 uSunTint;   // colour, how wide it glows
uniform vec4 uZenith;    // colour, amount of cloud
uniform vec4 uHorizon;   // colour, steepness of the waves
uniform vec4 uDeep;      // colour, amount of foam
uniform vec4 uScatter;   // colour, exposure
uniform vec4 uLamp;      // place, strength
uniform vec4 uLampTint;  // colour, width of its point in pixels
uniform vec4 uPaper;     // colour, metres in one tile of paper
uniform vec4 uDrift;     // how far the sea moved, how much of its waves the paper has, printed lines
uniform vec4 uEdge;      // where the chart ends: log of how far over how high; a rag of cloud: how far right of the lamp, how much
uniform sampler2D uWaves;
uniform sampler2D uGrain;

out vec4 fragColor;

const vec2 kMiddle = vec2(960.0, 540.0);
const int kTaps = 6;

vec3 slope(vec2 at, float size, float angle, float speed) {
  float c = cos(angle);
  float s = sin(angle);
  vec2 turned = vec2(c * at.x + s * at.y, c * at.y - s * at.x) / size;
  turned.x -= uUp.w * speed / size;
  vec3 found = texture(uWaves, fract(turned) * (512.0 / 514.0) + 1.0 / 514.0).xyz - 0.5;
  return vec3(c * found.x - s * found.y, s * found.x + c * found.y, found.z) * 8.0;
}

vec3 grain(vec2 at, float size) {
  return texture(uGrain, fract(at / size) * (512.0 / 514.0) + 1.0 / 514.0).xyz - 0.5;
}

float seen(float footprint, float size) {
  return 1.0 - smoothstep(0.02, 0.075, footprint / size);
}

vec3 heaven(vec3 way) {
  float high = max(way.z, 0.0);
  vec3 sky = mix(uHorizon.rgb, uZenith.rgb, 1.0 - exp(-high * 4.2));
  float near = max(dot(way, uSun.xyz), 0.0);
  sky += uSunTint.rgb * uSun.w * (0.10 * pow(near, 6.0) + 0.35 * pow(near, 90.0)) * uSunTint.w;
  return sky;
}

float rag(vec3 way) {
  if (uEdge.z <= 0.0) return 0.0;
  vec2 lamp = normalize(uLamp.xy - uEye.xy);
  vec2 at = vec2(way.x * lamp.y - way.y * lamp.x - uEdge.y, way.z - 0.010);
  float wide = at.x * 3.7;
  float shape = 1.0 - wide * wide - 0.9 * smoothstep(0.05, 0.24, at.y);
  float torn = grain(at * vec2(1.0, 3.4) + 3.0, 2.3).z * 1.6 + grain(at * vec2(1.0, 3.0) + 1.0, 0.9).z * 0.9 + grain(at * vec2(1.0, 2.4) + 2.0, 0.31).z * 0.35;
  return smoothstep(-0.1, 1.2, shape + torn) * smoothstep(-0.5, 0.8, shape) * smoothstep(-0.034, -0.010, way.z) * uEdge.z;
}

void main() {
  vec2 pixel = FlutterFragCoord().xy - kMiddle;
  vec3 way = normalize(uAhead.xyz * uRight.w + uRight.xyz * pixel.x - uUp.xyz * pixel.y);
  vec3 color = heaven(way);
  float chart = uAhead.w;
  float soaked = 0.0;
  vec3 toLamp = uLamp.xyz - uEye.xyz;
  float lampFar = length(toLamp);
  toLamp /= lampFar;
  float lampSeen = 1.0 - 0.99 * smoothstep(0.06, 0.50, rag(toLamp));

  if (way.z > 0.0 && uZenith.w > 0.0) {
    vec2 over = way.xy / (way.z + 0.06);
    vec2 drift = vec2(uUp.w * 0.002, 0.0);
    float cloud = grain(over + drift, 5.0).z + 0.55 * grain(over.yx + drift, 2.1).z + 0.3 * grain(over, 0.83).z;
    float cover = smoothstep(-0.02, 0.42, cloud) * uZenith.w * smoothstep(0.0, 0.10, way.z);
    color = mix(color, uSunTint.rgb * uSun.w * 0.42 + uZenith.rgb * 0.55, cover);
  }

  vec3 paper = vec3(0.0);
  if (way.z < 0.0) {
    float far = uEye.z / -way.z;
    vec2 at = uEye.xy + way.xy * far;
    float footprint = far / uRight.w * sqrt(1.0 / max(-way.z, 0.02));
    vec2 stretch = normalize(way.xy) * far / uRight.w / max(-way.z, 0.0005);
    float blur = max(footprint, length(stretch) / float(kTaps));
    float steep = uHorizon.w;
    vec2 water = at + uDrift.xy;

    float beyond = log(max(length(way.xy), 0.001) / -way.z) - uEdge.x;
    beyond += 0.42 * grain(at, uEye.z * 0.9 + 60.0).z + 0.16 * grain(at.yx, uEye.z * 0.21 + 14.0).z;
    chart *= 1.0 - smoothstep(-0.035, 0.035, beyond);
    soaked = smoothstep(-0.26, -0.02, beyond);

    vec4 sizes = vec4(620.0, 171.0, 47.0, 12.6);
    vec4 weight = vec4(0.052, 0.074, 0.082, 0.085) * steep;
    vec4 clear = vec4(seen(blur, sizes.x), seen(blur, sizes.y), seen(blur, sizes.z), seen(blur, sizes.w));
    vec3 swell = vec3(0.0);
    vec3 sea = vec3(0.0);
    vec3 chop = vec3(0.0);
    vec3 ripple = vec3(0.0);
    float uneven = 0.0;
    for (int tap = 0; tap < kTaps; tap++) {
      vec2 spot = water + stretch * ((float(tap) + 0.5) / float(kTaps) - 0.5);
      vec3 swellHere = slope(spot, sizes.x, 0.35, 9.0) * clear.x * weight.x;
      vec3 seaHere = slope(spot, sizes.y, 0.95, 5.6) * clear.y * weight.y;
      vec3 chopHere = slope(spot, sizes.z, 0.10, 3.1) * clear.z * weight.z;
      vec3 rippleHere = clear.w > 0.0 ? slope(spot, sizes.w, 0.70, 1.7) * clear.w * weight.w : vec3(0.0);
      vec2 lean = swellHere.xy + seaHere.xy + chopHere.xy + rippleHere.xy;
      swell += swellHere / float(kTaps);
      sea += seaHere / float(kTaps);
      chop += chopHere / float(kTaps);
      ripple += rippleHere / float(kTaps);
      uneven += dot(lean, lean) / float(kTaps);
    }
    vec2 leaning = swell.xy + sea.xy + chop.xy + ripple.xy;
    float dust = fract(sin(dot(floor(pixel), vec2(39.346, 11.135))) * 24634.6345) - 0.5;
    vec2 tilt = dust * 0.004 * steep + leaning;
    vec4 lost = weight * weight * (1.0 - clear * clear);
    float rough = 0.0011 + lost.x + lost.y + lost.z + lost.w + 0.5 * max(uneven - dot(leaning, leaning), 0.0);

    vec3 normal = normalize(vec3(-tilt, 1.0));
    vec3 toEye = -way;
    float facing = max(dot(normal, toEye), 0.0);
    float glance = 0.02 + 0.98 * pow(1.0 - facing, 5.0) / (1.0 + 9.0 * sqrt(rough));
    vec3 mirror = reflect(way, normal);
    float below = smoothstep(-0.16, 0.10, mirror.z);
    mirror.z = max(mirror.z, 0.0) + sqrt(rough) * 0.6;
    glance *= 0.35 + 0.65 * below;
    vec3 body3 = uDeep.rgb + uScatter.rgb * max(0.35 + 1.1 * (sea.z / max(weight.y, 0.001) * 0.10 + swell.z / max(weight.x, 0.001) * 0.10) + 1.6 * dot(tilt, -way.xy), 0.0);
    vec3 lit = mix(body3, heaven(normalize(mirror)), glance);

    vec3 bySun = normalize(uSun.xyz + toEye);
    vec2 miss = -bySun.xy / bySun.z - tilt;
    float spark = exp(-dot(miss, miss) / (2.0 * rough)) / rough;
    lit += (1.0 - smoothstep(0.05, 0.40, chart)) * uSunTint.rgb * uSun.w * min(spark * 0.0045 * (0.02 + 0.98 * pow(1.0 - max(dot(bySun, toEye), 0.0), 5.0)) * 9.0, 6.0);

    if (uLamp.w > 0.0) {
      vec3 ray = uLamp.xyz - vec3(at, 0.0);
      float reach = length(ray);
      vec3 byLamp = normalize(ray / reach + toEye);
      vec2 off = -byLamp.xy / max(byLamp.z, 0.001) - tilt;
      float glint = exp(-dot(off, off) / (2.0 * rough)) / rough;
      lit += uLampTint.rgb * uLamp.w * lampSeen * glint * glance * 90.0 / (reach + 40.0);
    }

    float crest = sea.z / max(weight.y, 0.001) * 0.55 + swell.z / max(weight.x, 0.001) * 0.35 + chop.z / max(weight.z, 0.001) * 0.45;
    vec2 streak = vec2(0.82 * water.x + 0.57 * water.y, 0.82 * water.y - 0.57 * water.x) * vec2(1.0, 0.42);
    float lace = grain(streak, 23.0).z * 1.7 + grain(streak, 7.0).z * 1.0 * clear.w;
    float cap = clear.z * smoothstep(2.05, 3.7, crest + lace + grain(water, 210.0).z * 1.1);
    lit = mix(lit, uSunTint.rgb * uSun.w * 0.5 + uHorizon.rgb * 0.4, cap * uDeep.w * (1.0 - smoothstep(0.02, 0.22, chart)));

    float haze = 1.0 - exp(-pow(far / uEye.w, 1.35));
    color = mix(lit, heaven(vec3(way.xy, 0.0)), haze);

    float fine = 1.0 - smoothstep(0.003, 0.02, footprint / uPaper.w);
    float body = 1.0 + 0.10 * grain(at, uPaper.w).x * fine + 0.10 * grain(at, uPaper.w * 7.0).z * (0.12 + 0.88 * uDrift.z);
    float still = smoothstep(0.10, 0.90, chart);
    float wet = uDrift.z * (1.0 - smoothstep(0.94, 1.0, chart));
    vec2 lie = mix(swell.xy + sea.xy * 0.85 + chop.xy * 0.5 + ripple.xy * 0.22, swell.xy * 0.26 + sea.xy * 0.05, still);
    body *= 1.0 + wet * dot(lie, uSun.xy) * 1.30;
    paper = uPaper.rgb * body * mix(vec3(1.0), vec3(0.62, 0.76, 0.80), soaked);
    vec2 cell = vec2(445.97, 480.0);
    vec2 printed = abs(fract(at / cell + 0.5) - 0.5) * cell;
    vec2 degree = abs(fract(at / cell * 5.0 + 0.5) - 0.5) * cell * 0.2;
    vec2 spread = max(vec2(footprint * 1.2), vec2(0.16));
    float bold = max(exp(-printed.x * printed.x / (spread.x * spread.x)), exp(-printed.y * printed.y / (spread.y * spread.y)));
    float thin = max(exp(-degree.x * degree.x / (spread.x * spread.x)), exp(-degree.y * degree.y / (spread.y * spread.y)));
    float ink = max(bold * 0.42, thin * 0.15) * min(1.0, 0.5 / spread.x + 0.25) * uDrift.w;
    paper = mix(paper, uPaper.rgb * vec3(0.35, 0.52, 0.62), ink);
    vec3 air = pow(1.0 - exp(-heaven(vec3(way.xy, 0.0)) * uScatter.w), vec3(1.0 / 2.2));
    paper = mix(paper, air, haze * 0.92);
  }

  float torn = rag(way);
  if (torn > 0.0) {
    float behind = acos(clamp(dot(way, toLamp), -1.0, 1.0));
    vec3 through = uLampTint.rgb * (0.010 * exp(-behind * 22.0) + 0.016 * exp(-behind * 75.0));
    color = color * (1.0 - 0.52 * torn) + through * torn * (1.25 - torn);
  }

  float width = uLampTint.w;
  if (width > 0.0) {
    vec3 where = vec3(dot(toLamp, uRight.xyz), dot(toLamp, uUp.xyz), dot(toLamp, uAhead.xyz));
    vec2 place = vec2(where.x, -where.y) / max(where.z, 0.01) * uRight.w;
    float away = length(pixel - place) / width;
    color += uLampTint.rgb * lampSeen * step(0.01, where.z) * (3.2 * exp(-away * away) + 0.16 * exp(-away * 0.42) + 0.012 * exp(-away * 0.07));
  }

  color = 1.0 - exp(-color * uScatter.w);
  color = pow(color, vec3(1.0 / 2.2));
  if (way.z < 0.0) color = mix(color, paper, chart);
  float speck = fract(sin(dot(floor(pixel), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
  fragColor = vec4(clamp(color + speck * 0.009, 0.0, 1.0), 1.0);
}
