// Mixes the colors of a gradient sky into what was baked of it: the source
// holds how much its zenith, horizon and ground count in red, green and blue.

precision highp float;

uniform SkyMixInfo {
  vec4 zenith;
  vec4 horizon;
  vec4 ground;
}
mix_info;

uniform sampler2D weights;

in vec2 v_uv;

out vec4 frag_color;

void main() {
  vec3 weight = texture(weights, v_uv).rgb;
  frag_color = vec4(weight.r * mix_info.zenith.rgb +
                        weight.g * mix_info.horizon.rgb +
                        weight.b * mix_info.ground.rgb,
                    1.0);
}
