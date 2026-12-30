precision highp float;

uniform DepthRange {
  float far;
  float pad0;
  float pad1;
  float pad2;
}
range;

uniform sampler2D depth;

in vec2 v_uv;
out vec4 frag_color;

void main() {
  float away = texture(depth, v_uv).r;
  float share = away <= 0.0 ? 1.0 : clamp(away / range.far, 0.0, 1.0);
  float steps = floor(share * 16777215.0 + 0.5);
  float high = floor(steps / 65536.0);
  float middle = floor((steps - high * 65536.0) / 256.0);
  float low = steps - high * 65536.0 - middle * 256.0;
  frag_color = vec4(high / 255.0, middle / 255.0, low / 255.0, 1.0);
}
