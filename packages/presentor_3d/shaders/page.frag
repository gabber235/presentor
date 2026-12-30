precision highp float;

uniform sampler2D page;

in vec2 v_uv;
out vec4 frag_color;

void main() {
  vec4 color = texture(page, v_uv);
  frag_color = color.a <= 0.0 ? vec4(0.0) : vec4(color.rgb / color.a, color.a);
}
