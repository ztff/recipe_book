#version 460 core
#include <flutter/runtime_effect.glsl>

// 纸纤维（1.8.95）。
//
// 目标不是"看得出纹理"，而是"这块底别像塑料膜"。两件事：
// 1. 纤维：横向拉长的值噪声，纸浆定形的方向感；
// 2. 厚薄：超大尺度的低频噪声，一块一块的不均匀，肉眼几乎说不出，但让
//    纯色平面活过来。
// 全部是 hash 出来的，没有随机种子输入，所以每次画都一样，不会闪。
//
// uInk.a 就是最大不透明度（调用点给 0.05 左右）；输出是 premultiplied。

uniform vec2 uSize;   // 物理像素宽高（FlutterFragCoord 是物理像素）
uniform vec4 uInk;    // rgb = 墨色，a = 最大强度

out vec4 fragColor;

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  float a = hash21(i);
  float b = hash21(i + vec2(1.0, 0.0));
  float c = hash21(i + vec2(0.0, 1.0));
  float d = hash21(i + vec2(1.0, 1.0));
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
  float v = 0.0;
  float amp = 0.5;
  for (int i = 0; i < 4; i++) {
    v += amp * vnoise(p);
    p *= 2.03;
    amp *= 0.5;
  }
  return v;
}

void main() {
  vec2 px = FlutterFragCoord().xy;
  vec2 uv = px / max(uSize, vec2(1.0));

  // 纤维：x 方向压慢、y 方向压快，噪声就被拉成一条条细丝。
  float fiber = fbm(vec2(px.x * 0.13, px.y * 0.42));
  // 颗粒：各向同性，补上纤维之间的空。
  float grain = fbm(px * 0.50);
  float h = fiber * 0.52 + grain * 0.48;

  // 中段以上才落墨。1.8.95 调了两轮：第一版阈值 0.46 时整片几乎是纯色，
  // 第二版 0.34 又重到像麻布——0.42 起、0.90 收，峰值不变但覆盖率减半。
  float a = smoothstep(0.40, 0.88, h);

  // 厚薄：中低频，最多 ±15% 的浮动——只在整片看的尺度上有点不均匀，
  // 不能大到像脏了一块。
  float mottle = fbm(uv * vec2(5.0, 7.0));
  a *= mix(0.85, 1.15, mottle);

  a = clamp(a, 0.0, 1.0) * uInk.a;
  fragColor = vec4(uInk.rgb * a, a);
}
