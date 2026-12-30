// The small unevenness of a real material, made from noise in the space of the
// solid itself, so it needs no texture coordinates and moves along with it.

highp float GrainHash(highp vec3 cell) {
  highp vec3 p = fract(cell * 0.1031);
  p += dot(p, p.zyx + 31.32);
  return fract((p.x + p.y) * p.z);
}

// Value noise from 0 to 1 in w and its slope in xyz.
highp vec4 GrainNoise(highp vec3 at) {
  highp vec3 cell = floor(at);
  highp vec3 f = at - cell;
  highp vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  highp vec3 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
  highp float a = GrainHash(cell);
  highp float b = GrainHash(cell + vec3(1.0, 0.0, 0.0));
  highp float c = GrainHash(cell + vec3(0.0, 1.0, 0.0));
  highp float d = GrainHash(cell + vec3(1.0, 1.0, 0.0));
  highp float e = GrainHash(cell + vec3(0.0, 0.0, 1.0));
  highp float g = GrainHash(cell + vec3(1.0, 0.0, 1.0));
  highp float h = GrainHash(cell + vec3(0.0, 1.0, 1.0));
  highp float i = GrainHash(cell + vec3(1.0, 1.0, 1.0));
  highp vec4 front = vec4(a, b - a, c - a, a - b - c + d);
  highp vec4 back = vec4(e, g - e, h - e, e - g - h + i);
  highp vec4 k = mix(front, back, u.z);
  return vec4((k.y + k.w * u.y) * du.x, (k.z + k.w * u.x) * du.y,
              dot(back - front, vec4(1.0, u.x, u.y, u.x * u.y)) * du.z,
              k.x + k.y * u.x + k.z * u.y + k.w * u.x * u.y);
}

void AddGrain(inout MaterialInputs material) {
  highp vec4 world = vec4(v_position, 1.0);
  highp vec3 own = vec3(dot(texture_transforms.grain_x, world),
                        dot(texture_transforms.grain_y, world),
                        dot(texture_transforms.grain_z, world));
  highp vec4 grain = texture_transforms.grain;
  highp vec3 fine = own / grain.x;
  // Bumps smaller than two dots of the screen would flicker, so they go and
  // leave the surface as much duller as they made it.
  highp float dots = length(fwidth(fine));
  float seen = 1.0 - smoothstep(0.25, 0.8, float(dots));
  if (grain.y > 0.0) {
    if (seen > 0.0) {
      highp vec3 slope =
          GrainNoise(fine).xyz + GrainNoise(fine * 2.17 + 7.3).xyz * 0.8;
      vec3 bent = slope.x * normalize(texture_transforms.grain_x.xyz) +
                  slope.y * normalize(texture_transforms.grain_y.xyz) +
                  slope.z * normalize(texture_transforms.grain_z.xyz);
      bent -= material.normal * dot(bent, material.normal);
      material.normal =
          normalize(material.normal - bent * float(grain.y) * seen);
    }
    material.roughness = clamp(
        sqrt(material.roughness * material.roughness +
             float(grain.y * grain.y) * 0.5 * (1.0 - seen)),
        0.0, 1.0);
  }
  if (grain.w > 0.0) {
    highp vec3 broad = own / grain.z;
    float patch_ = float(GrainNoise(broad).w * 0.62 +
                         GrainNoise(broad * 2.63 + 3.1).w * 0.38);
    float share = (smoothstep(0.25, 0.75, patch_) * 2.0 - 1.0) * float(grain.w);
    material.base_color.rgb *= 1.0 + share;
    material.roughness = clamp(material.roughness - share * 0.25, 0.05, 1.0);
  }
}
