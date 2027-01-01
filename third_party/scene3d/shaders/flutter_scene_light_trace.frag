// Traces the irradiance probes' rays in a fragment shader, for devices without
// compute. One texel per (probe, ray), 8x8 rays to a probe tile, holding the
// radiance a ray sees and its distance, negated behind a one-sided face.
//
// The scene is two trees over world-space triangles, one for what stands still
// and one for what moves, in float textures. A tree keeps its nodes in up to
// eight orders, one per octant of ray directions, so a stackless walk still
// meets near boxes first. Every loop has a fixed bound, so a broken tree
// cannot hang the device.

#include <diffuse_sh.glsl>
#include <irradiance_field.glsl>
#include <irradiance_rays.glsl>
#include <texture.glsl>

uniform LightTraceInfo {
  mat4 ray_rotation;
  mat4 environment_transform;
  // xyz: probe spacing. w: the farthest distance a probe records.
  vec4 grid_spacing;
  // xyz: lattice index of the minimum-corner probe.
  vec4 grid_anchor;
  // xyz: probe counts. w: probe tiles per row.
  vec4 grid_counts;
  // xyz: toward the sun. w: 1 when there is one.
  vec4 sun_direction;
  // rgb: its radiance. w: the firefly luminance clamp.
  vec4 sun_radiance;
  // x: environment intensity. y: 1 to add the field's own light at a hit.
  // z: light count. w: the roughness a miss reads the sky at.
  vec4 params;
  // x: nodes per order. y: orders. z: first triangle texel. w: first
  // material texel.
  vec4 still;
  vec4 moving;
  // xy: the scheduled tile rows. z: probe count. w: width of the trees.
  vec4 schedule;
  // x: edge of a probe's square of remembered rays. y: how many sets they are
  // shot in. z: the set of this frame, or below 0 for all.
  vec4 memory;
  // Four per punctual light, the lit shader's first four parameter texels.
  vec4 lights[64];
}
info;

uniform FieldInfo {
  highp vec4 gi_grid;
  highp vec4 gi_anchor;
  highp vec4 gi_counts;
  highp vec4 gi_atlas;
  highp vec4 gi_visibility;
}
frag_info;

uniform highp sampler2D irradiance_field;
uniform RadianceSampler prefiltered_radiance;
uniform highp sampler2D still_tree;
uniform highp sampler2D moving_tree;
// The rays as they were, for those that are not shot anew.
uniform highp sampler2D before;

#include <irradiance_receiver.glsl>

out vec4 frag_color;

const float kPi = 3.14159265358979323846;
const float kNoHit = 1e30;
const int kMaxLeaf = 7;
const int kMaxLights = 16;

// The moving tree is walked first, then the still one, in one loop. The walk
// stands in the program once on purpose: compilers copy a function to every
// place that calls it, and with several copies of these loops some of them
// need minutes.
const int kMaxTotal = 320;

struct Hit {
  highp float t;
  // The hit triangle's first texel, or -1.
  int texel;
  bool moving;
};

highp vec4 At(bool moving, int index) {
  int wide = int(info.schedule.w);
  int row = index / wide;
  ivec2 place = ivec2(index - row * wide, row);
  return moving ? texelFetch(moving_tree, place, 0)
                : texelFetch(still_tree, place, 0);
}

int TreeBase(vec4 tree, highp vec3 direction) {
  int order = tree.y < 1.5 ? 0
      : (direction.x < 0.0 ? 1 : 0) + (direction.y < 0.0 ? 2 : 0) +
            (direction.z < 0.0 ? 4 : 0);
  return order * int(tree.x);
}

// The first of the two texels of the material of triangle [texel]: its albedo,
// and in w 1 when it is lit from both sides or -1 when it is loose.
highp vec4 SurfaceOf(bool moving, int texel) {
  return At(false, int(info.still.w) + int(At(moving, texel).w) * 2);
}

// A ray that starts inside something loose leaves it unseen, so that a probe
// the thing passes over goes on measuring the light around it.
Hit Trace(highp vec3 origin, highp vec3 direction, highp float reach,
          bool any_hit) {
  Hit hit;
  hit.t = reach;
  hit.texel = -1;
  hit.moving = false;
  highp vec3 inverse_direction = 1.0 / direction;
  bool moving = info.moving.x > 0.5;
  vec4 tree = moving ? info.moving : info.still;
  int base = TreeBase(tree, direction);
  int node = 0;
  for (int i = 0; i < kMaxTotal; i++) {
    if (node < 0) {
      if (!moving) break;
      moving = false;
      tree = info.still;
      base = TreeBase(tree, direction);
      node = 0;
    }
    highp vec4 low = At(moving, (base + node) * 2);
    highp vec4 high = At(moving, (base + node) * 2 + 1);
    highp vec3 near = (low.xyz - origin) * inverse_direction;
    highp vec3 far = (high.xyz - origin) * inverse_direction;
    highp vec3 t0 = min(near, far);
    highp vec3 t1 = max(near, far);
    highp float enter = max(max(t0.x, t0.y), max(t0.z, 0.0));
    highp float leave = min(min(t1.x, t1.y), min(t1.z, hit.t));
    bool inside = enter <= leave;
    if (inside && high.w < 0.0) {
      node += 1;
      continue;
    }
    if (inside) {
      int packed_leaf = int(high.w);
      int first = packed_leaf / 8;
      int count = packed_leaf - first * 8;
      for (int k = 0; k < kMaxLeaf; k++) {
        if (k >= count) break;
        int texel = int(tree.z) + (first + k) * 3;
        highp vec3 v0 = At(moving, texel).xyz;
        highp vec3 e1 = At(moving, texel + 1).xyz;
        highp vec3 e2 = At(moving, texel + 2).xyz;
        highp vec3 p = cross(direction, e2);
        highp float det = dot(e1, p);
        highp float inverse_det = abs(det) < 1e-12 ? 0.0 : 1.0 / det;
        highp vec3 s = origin - v0;
        highp float u = dot(s, p) * inverse_det;
        highp vec3 q = cross(s, e1);
        highp float v = dot(direction, q) * inverse_det;
        highp float t = dot(e2, q) * inverse_det;
        if (inverse_det != 0.0 && u >= 0.0 && v >= 0.0 && u + v <= 1.0 &&
            t > 1e-5 && t < hit.t &&
            (any_hit || det > 0.0 || SurfaceOf(moving, texel).w > -0.5)) {
          hit.t = t;
          hit.texel = texel;
          hit.moving = moving;
        }
      }
      if (any_hit && hit.texel >= 0) break;
    }
    node = int(low.w);
  }
  return hit;
}

// What light [i] gives a surface that faces [normal], before its shadow, with
// the way to it and how far it is.
vec3 PunctualLight(int i, highp vec3 position, vec3 normal,
                   out highp vec3 to_light, out highp float distance) {
  vec4 l0 = info.lights[i * 4];
  vec4 l1 = info.lights[i * 4 + 1];
  vec4 l2 = info.lights[i * 4 + 2];
  vec4 l3 = info.lights[i * 4 + 3];
  vec3 radiance = l1.rgb;
  to_light = -normalize(l2.xyz + vec3(0.0, 0.0, 1e-9));
  distance = kNoHit;
  if (l0.w >= 0.5) {
    highp vec3 offset = l0.xyz - position;
    highp float dist_sq = dot(offset, offset);
    distance = sqrt(max(dist_sq, 1e-8));
    to_light = offset / distance;
    float factor = dist_sq * l1.w * l1.w;
    float window = clamp(1.0 - factor * factor, 0.0, 1.0);
    if (l0.w > 2.5) {
      // A panel, taken as one point in its middle that shines from its face.
      float size = l2.w * l3.w;
      float facing = max(dot(cross(l2.xyz, l3.xyz), to_light), 0.0);
      return radiance * window * window * facing * size /
             max(dist_sq, size) * max(dot(normal, to_light), 0.0);
    }
    radiance *= (window * window) /
                max(pow(max(dist_sq, l3.w * l3.w), l3.z * 0.5), 1e-4);
    if (l0.w > 1.5) {
      float cone =
          clamp(dot(normalize(l2.xyz), -to_light) * l2.w + l3.x, 0.0, 1.0);
      radiance *= cone * cone;
    }
  }
  return radiance * max(dot(normal, to_light), 0.0);
}

vec3 FieldIrradiance(highp vec3 position, vec3 normal, vec3 toward_probe) {
  vec3 environment_normal = mat3(info.environment_transform) * normal;
  vec3 irradiance =
      max(EvaluateDiffuseSH(irradiance_field, environment_normal, 0),
          vec3(0.0)) *
      info.params.x;
  float coverage = IrradianceFieldCoverage(position);
  return mix(irradiance,
             SampleIrradianceField(position, normal, toward_probe), coverage);
}

void main() {
  highp vec2 frag = floor(gl_FragCoord.xy);
  float edge = info.memory.x;
  highp vec2 tile = floor(frag / edge);
  highp float probe = tile.y * info.grid_counts.w + tile.x;
  if (tile.y < info.schedule.x || tile.y >= info.schedule.y ||
      probe >= info.schedule.z) {
    frag_color = texelFetch(before, ivec2(frag), 0);
    return;
  }
  highp float ray = (frag.y - tile.y * edge) * edge + frag.x - tile.x * edge;
  if (info.memory.z >= 0.0 &&
      abs(mod(ray, info.memory.y) - info.memory.z) > 0.5) {
    frag_color = texelFetch(before, ivec2(frag), 0);
    return;
  }

  highp vec3 counts = info.grid_counts.xyz;
  highp vec3 slot = vec3(mod(probe, counts.x),
                         mod(floor(probe / counts.x), counts.y),
                         floor(probe / (counts.x * counts.y)));
  highp vec3 lattice = info.grid_anchor.xyz +
                       ProbeWrapSlot(slot - info.grid_anchor.xyz, counts);
  highp vec3 relocation =
      info.params.y > 0.5
          ? texelFetch(irradiance_field,
                       ivec2(int(tile.x), int(kProbeStateOriginY + tile.y)), 0)
                .xyz
          : vec3(0.0);
  highp vec3 origin = lattice * info.grid_spacing.xyz + relocation;
  highp vec3 direction = ProbeRayDirection(ray, edge * edge, mat3(info.ray_rotation));

  float max_distance = info.grid_spacing.w;
  float epsilon = 1e-3 * min(info.grid_spacing.x,
                             min(info.grid_spacing.y, info.grid_spacing.z));
  highp vec3 from = origin;
  highp vec3 toward = direction;
  highp float reach = kNoHit;
  vec3 waiting = vec3(0.0);
  vec3 irradiance = vec3(0.0);
  vec4 surface = vec4(0.0);
  vec3 emission = vec3(0.0);
  vec3 normal = vec3(0.0);
  highp vec3 position = origin;
  float seen = max_distance;
  bool missed = false;
  bool behind = false;
  int lights = int(info.params.z);

  // Turn 0 finds what the ray sees, turn 1 asks for the sun there, the
  // others for the lamps.
  for (int turn = 0; turn < 2 + kMaxLights; turn++) {
    if (turn >= 2 + lights) break;
    if (turn == 1) {
      waiting = info.sun_direction.w > 0.5
                    ? info.sun_radiance.rgb *
                          max(dot(normal, info.sun_direction.xyz), 0.0)
                    : vec3(0.0);
      toward = info.sun_direction.xyz;
      reach = kNoHit;
    } else if (turn > 1) {
      waiting = PunctualLight(turn - 2, position, normal, toward, reach);
    }
    if (turn > 0 && max(waiting.r, max(waiting.g, waiting.b)) <= 0.0) {
      continue;
    }
    Hit hit = Trace(from, toward, reach, turn > 0);
    if (turn > 0) {
      if (hit.texel < 0) irradiance += waiting;
      continue;
    }
    if (hit.texel < 0) {
      missed = true;
      break;
    }
    highp vec4 t0 = At(hit.moving, hit.texel);
    highp vec3 e1 = At(hit.moving, hit.texel + 1).xyz;
    highp vec3 e2 = At(hit.moving, hit.texel + 2).xyz;
    int material = int(info.still.w) + int(t0.w) * 2;
    surface = At(false, material);
    emission = At(false, material + 1).rgb;
    normal = normalize(cross(e1, e2));
    seen = min(hit.t, max_distance);
    if (dot(normal, direction) > 0.0) {
      if (surface.w < 0.5) {
        behind = true;
        break;
      }
      normal = -normal;
    }
    position = origin + direction * hit.t + normal * epsilon;
    from = position;
  }

  if (missed) {
    vec3 sky = SampleRadianceEnv(prefiltered_radiance,
                                 mat3(info.environment_transform) * direction,
                                 info.params.w) *
               info.params.x;
    frag_color =
        vec4(ProbeClampLuminance(sky, info.sun_radiance.w), max_distance);
    return;
  }
  if (behind) {
    frag_color = vec4(0.0, 0.0, 0.0, -seen * 0.2);
    return;
  }
  vec3 radiance = emission + surface.rgb * (1.0 / kPi) * irradiance;
  if (info.params.y > 0.5) {
    radiance += surface.rgb * FieldIrradiance(position, normal, -direction);
  }
  frag_color = vec4(ProbeClampLuminance(radiance, info.sun_radiance.w), seen);
}
