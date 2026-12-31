// The same as flutter_scene_sky_mix.frag for one face and mip of a radiance
// cubemap.

precision highp float;

uniform SkyMixCubeInfo {
  vec4 zenith;
  vec4 horizon;
  vec4 ground;
  // The world basis of the face, as in
  // flutter_scene_prefilter_radiance_cube.frag. The w of face_right is the mip.
  vec4 face_right;
  vec4 face_up;
  vec4 face_forward;
}
mix_info;

uniform samplerCube weights;

in vec2 v_uv;

out vec4 frag_color;

void main() {
  vec3 direction = mix_info.face_forward.xyz +
                   (v_uv.x * 2.0 - 1.0) * mix_info.face_right.xyz +
                   (v_uv.y * 2.0 - 1.0) * mix_info.face_up.xyz;
  vec3 weight = textureLod(weights, direction, mix_info.face_right.w).rgb;
  frag_color = vec4(weight.r * mix_info.zenith.rgb +
                        weight.g * mix_info.horizon.rgb +
                        weight.b * mix_info.ground.rgb,
                    1.0);
}
