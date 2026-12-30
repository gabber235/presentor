// Packs a float texture into eight bits a channel with a shared exponent, so
// that a test can read it back.

uniform highp sampler2D source;

out vec4 frag_color;

void main() {
  highp vec3 value =
      max(texelFetch(source, ivec2(floor(gl_FragCoord.xy)), 0).rgb, vec3(0.0));
  highp float most = max(value.r, max(value.g, max(value.b, 1e-9)));
  highp float power = clamp(ceil(log2(most)), -60.0, 60.0);
  frag_color = vec4(value / exp2(power), (power + 128.0) / 255.0);
}
