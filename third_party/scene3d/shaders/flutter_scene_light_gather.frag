// Gathers each probe's rays into its octahedral tile of the irradiance or the
// depth-moment accumulator, as flutter_scene_gi_gather.comp does.

#include <irradiance_field.glsl>

uniform LightGatherInfo {
  // x: stored tile edge. y: interior edge. z: probe tiles per row. w: 1 for
  // depth moments.
  vec4 region;
  // x: probe count. y: the farthest recorded distance. zw: the scheduled tile
  // rows.
  vec4 grid;
  // x: edge of a probe's square of remembered rays.
  vec4 memory;
}
info;

uniform highp sampler2D rays;
uniform highp sampler2D directions;

out vec4 frag_color;

void main() {
  highp vec2 texel = floor(gl_FragCoord.xy);
  float tile_edge = info.region.x;
  float interior = info.region.y;
  highp vec2 tile = floor(texel / tile_edge);
  vec2 local = texel - tile * tile_edge;
  highp float probe = tile.y * info.region.z + tile.x;
  if (tile.x >= info.region.z || probe >= info.grid.x ||
      tile.y < info.grid.z || tile.y >= info.grid.w || local.x < 1.0 ||
      local.y < 1.0 || local.x > interior || local.y > interior) {
    frag_color = vec4(0.0);
    return;
  }
  vec3 way = ProbeOctDecode(clamp((local - vec2(0.5)) / interior, 0.0, 1.0));
  int edge = int(info.memory.x);
  int count = edge * edge;
  ivec2 first = ivec2(tile) * edge;
  bool depth = info.region.w > 0.5;
  vec4 sum = vec4(0.0);
  for (int r = 0; r < 256; r++) {
    if (r >= count) break;
    float cosine = dot(way, texelFetch(directions, ivec2(r, 0), 0).xyz);
    if (cosine <= (depth ? 0.87 : 0.0)) continue;
    int row = r / edge;
    highp vec4 seen =
        texelFetch(rays, first + ivec2(r - row * edge, row), 0);
    if (depth) {
      float lobe = pow(cosine, 50.0);
      float d = min(abs(seen.w) / info.grid.y, 1.0);
      sum += vec4(d * lobe, d * d * lobe, 0.0, lobe);
    } else {
      sum += vec4(seen.rgb * cosine, cosine);
    }
  }
  frag_color = sum;
}
