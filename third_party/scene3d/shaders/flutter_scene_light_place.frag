// Copies the probe states into their rows of the field's atlas.

uniform LightPlaceInfo {
  // x: the first row. y: rows. z: columns.
  vec4 region;
}
info;

uniform highp sampler2D source;

out vec4 frag_color;

void main() {
  highp vec2 texel = floor(gl_FragCoord.xy) - vec2(0.0, info.region.x);
  if (texel.y < 0.0 || texel.y >= info.region.y || texel.x >= info.region.z) {
    discard;
  }
  frag_color = texelFetch(source, ivec2(texel), 0);
}
