// Moves each probe away from what it sits in or against, and retires it when
// it stays inside, as flutter_scene_gi_probe_state.comp does. One texel per
// probe: the offset in rgb, 1 in alpha when retired.

uniform LightStateInfo {
  // xyz: probe spacing. w: the distance kept from front faces.
  vec4 grid_spacing;
  // x: probe count. y: tiles per row. z: 1 to forget every offset. w: 1 to
  // let probes move.
  vec4 grid;
  // xy: the scheduled tile rows. z: edge of a probe's square of remembered
  // rays.
  vec4 schedule;
}
info;

uniform highp sampler2D rays;
uniform highp sampler2D directions;
uniform highp sampler2D before;

out vec4 frag_color;

void main() {
  highp vec2 tile = floor(gl_FragCoord.xy);
  highp vec4 old = texelFetch(before, ivec2(tile), 0);
  if (info.grid.z > 0.5) old = vec4(0.0);
  if (tile.y * info.grid.y + tile.x >= info.grid.x ||
      tile.y < info.schedule.x || tile.y >= info.schedule.y) {
    frag_color = old;
    return;
  }
  float backfaces = 0.0;
  float closest_back = 1e30;
  vec3 closest_back_direction = vec3(0.0);
  float closest_front = 1e30;
  vec3 closest_front_direction = vec3(0.0);
  float farthest_front = 0.0;
  vec3 farthest_front_direction = vec3(0.0);
  int edge = int(info.schedule.z);
  int count = edge * edge;
  ivec2 first = ivec2(tile) * edge;
  for (int r = 0; r < 256; r++) {
    if (r >= count) break;
    int row = r / edge;
    float distance =
        texelFetch(rays, first + ivec2(r - row * edge, row), 0).w;
    vec3 direction = texelFetch(directions, ivec2(r, 0), 0).xyz;
    if (distance < 0.0) {
      backfaces += 1.0;
      distance = -distance * 5.0;
      if (distance < closest_back) {
        closest_back = distance;
        closest_back_direction = direction;
      }
    } else {
      if (distance < closest_front) {
        closest_front = distance;
        closest_front_direction = direction;
      }
      if (distance > farthest_front) {
        farthest_front = distance;
        farthest_front_direction = direction;
      }
    }
  }
  float keep_away = info.grid_spacing.w;
  bool inside = backfaces > 0.25 * float(count);
  vec3 offset = old.xyz;
  vec3 moved = offset;
  if (inside && closest_back < 1e30) {
    moved = offset + closest_back_direction * (closest_back + keep_away * 0.5);
  } else if (closest_front < keep_away) {
    if (dot(closest_front_direction, farthest_front_direction) <= 0.0) {
      moved = offset + farthest_front_direction * min(farthest_front, keep_away);
    }
  } else if (dot(offset, offset) > 0.0) {
    float back = min(closest_front - keep_away, length(offset));
    moved = offset - normalize(offset) * back;
  }
  if (info.grid.w > 0.5 &&
      all(lessThanEqual(abs(moved / info.grid_spacing.xyz), vec3(0.45)))) {
    offset = moved;
  }
  frag_color = vec4(offset, inside ? 1.0 : 0.0);
}
