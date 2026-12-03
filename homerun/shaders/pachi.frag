#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

// パチンコ文字シェーダー
// uSharp: R=本体 G=色ライン B=金フチ（それぞれ膨張済みマスク）
// uBlur : uSharp をぼかしたもの（面取りの高さ＝法線計算用）
// uAux  : R=黒フチ G=暗線 B=光彩（ぼかし済み）
uniform vec2 uSize;
uniform float uTime;
uniform float uScale;   // 文字サイズ(px)
uniform vec4 uFillA;
uniform vec4 uFillB;
uniform vec4 uFillC;
uniform vec4 uFillD;
uniform vec4 uRing;
uniform vec4 uGlow;
uniform vec4 uParams;   // x:虹 y:軽量 z:厚み w:荒さ
uniform sampler2D uSharp;
uniform sampler2D uBlur;
uniform sampler2D uAux;

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = hash(i);
  float b = hash(i + vec2(1.0, 0.0));
  float c = hash(i + vec2(0.0, 1.0));
  float d = hash(i + vec2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  for (int i = 0; i < 4; i++) {
    v += a * vnoise(p);
    p *= 2.03;
    a *= 0.5;
  }
  return v;
}

vec3 hsv(float h, float s, float v) {
  vec3 k = clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
  return v * mix(vec3(1.0), k, s);
}

vec2 UV(vec2 p) { return clamp(p / uSize, vec2(0.0), vec2(1.0)); }
vec4 TS(vec2 p) { return texture(uSharp, UV(p)); }
vec4 TB(vec2 p) { return texture(uBlur, UV(p)); }
vec4 TA(vec2 p) { return texture(uAux, UV(p)); }

// 下から重ねる（プリマルチプライド）
void over(inout vec3 P, inout float A, vec3 c, float cov) {
  cov = clamp(cov, 0.0, 1.0);
  P = c * cov + P * (1.0 - cov);
  A = cov + A * (1.0 - cov);
}

void main() {
  vec2 pos = FlutterFragCoord().xy;
  float s = uScale;
  float rough = uParams.w;
  bool light = uParams.y > 0.5;
  vec2 np = pos / s;
  vec3 P = vec3(0.0);
  float A = 0.0;

  // ---- 筆の荒れ：輪郭のギザギザ＋横に流れる毛先の筋 ----
  float j1 = fbm(np * 7.0);
  float j2 = fbm(np * 7.0 + vec2(5.2, 1.3));
  float hair = vnoise(vec2(np.x * 1.2, np.y * 22.0));
  float hair2 = vnoise(vec2(np.x * 0.8 + 3.1, np.y * 47.0));
  vec2 disp = (vec2(j1, j2) - 0.5) * s * 0.022 * rough;
  disp.x += ((hair - 0.5) * 0.035 + (hair2 - 0.5) * 0.02) * s * rough;
  vec2 q = pos + disp;

  vec4 sh = TS(q);
  vec4 ax = TA(q);
  vec4 bl = TB(q);

  // 時間で流れる光沢の帯
  float sweep = fract(uTime * 0.3) * 2.8 - 0.9;
  float band = exp(-pow((dot(pos / uSize, vec2(0.75, 0.45)) - sweep) * 6.0, 2.0));

  // ---- 光彩 ----
  over(P, A, uGlow.rgb, smoothstep(0.0, 0.9, ax.b) * 0.75);

  // ---- 金の押し出し（立体） ----
  if (!light) {
    vec2 dir = normalize(vec2(0.5, 1.0));
    float depth = uParams.z * s;
    float ext = 0.0;
    float extK = 0.0;
    for (int i = 0; i < 7; i++) {
      float fk = float(7 - i) / 7.0;
      float e = TA(q - dir * depth * fk).r;
      if (e > 0.5) {
        ext = max(ext, e);
        extK = fk;
      }
    }
    // 側面の金：奥ほど暗く、縦の筋で金属っぽく
    float stripe = 0.5 + 0.5 * sin(pos.x / s * 40.0 + pos.y / s * 8.0);
    vec3 extCol = mix(vec3(1.0, 0.86, 0.36), vec3(0.55, 0.3, 0.02), extK);
    extCol *= 0.8 + 0.3 * stripe;
    // 押し出しの外周は黒線
    float extEdge = smoothstep(0.5, 0.9, ext);
    over(P, A, vec3(0.03, 0.01, 0.0), ext);
    over(P, A, extCol, extEdge * 0.98);
  }

  // ---- 黒フチ ----
  over(P, A, vec3(0.03, 0.0, 0.03), ax.r);

  // ---- 金の面取りフチ（光を当てて陰影） ----
  vec2 e = vec2(1.2, 0.0);
  float hc = bl.b - 0.6 * bl.g;
  float hx = (TB(q + e.xy).b - 0.6 * TB(q + e.xy).g) - (TB(q - e.xy).b - 0.6 * TB(q - e.xy).g);
  float hy = (TB(q + e.yx).b - 0.6 * TB(q + e.yx).g) - (TB(q - e.yx).b - 0.6 * TB(q - e.yx).g);
  vec3 n = normalize(vec3(-hx * 7.0, -hy * 7.0, 0.42 + 0.0 * hc));
  vec3 L = normalize(vec3(-0.55, -0.75, 0.6));
  float diff = clamp(dot(n, L), 0.0, 1.0);
  float spec = pow(clamp(dot(reflect(-L, n), vec3(0.0, 0.0, 1.0)), 0.0, 1.0), 18.0);
  // 金メッキ：反射ベクトルで空(明)と地平線(暗)を映し込む
  vec3 R = reflect(vec3(0.0, 0.0, -1.0), n);
  float yy = R.y * 0.85 + R.x * 0.35 - 0.06;
  vec3 gold = yy < 0.0
      ? mix(vec3(1.0, 0.93, 0.58), vec3(1.0, 0.72, 0.1), smoothstep(-0.85, -0.02, yy))
      : mix(vec3(0.3, 0.14, 0.0), vec3(0.98, 0.68, 0.14), smoothstep(0.03, 0.75, yy));
  gold *= 0.66 + 0.42 * diff;
  gold += spec * vec3(1.0, 0.96, 0.85) + band * 0.55;
  over(P, A, gold, sh.b);

  // ---- 色ライン（赤など） ----
  vec3 ringC = uRing.rgb * (0.55 + 0.75 * diff) + spec * 0.35;
  over(P, A, ringC, sh.g);

  // ---- 暗線 ----
  over(P, A, vec3(0.06, 0.0, 0.08), ax.g);

  // ---- 本体 ----
  float fill = sh.r;
  // かすれ：本体の縁の近くに毛先の筋で穴を開ける
  float edgeZone = smoothstep(0.62, 0.38, bl.r);
  float kasure = smoothstep(0.62, 0.9, vnoise(vec2(np.x * 1.6 + 9.0, np.y * 36.0)));
  fill *= 1.0 - kasure * edgeZone * 0.9 * rough;

  vec2 uv = pos / uSize;
  vec3 fc;
  if (uParams.x > 0.5) {
    float hue = fract((uv.x * 0.55 + uv.y * 0.75) * 0.85 + uTime * 0.12 + 0.78);
    fc = hsv(hue, 0.78, 1.0);
  } else {
    float t = clamp(uv.x * 0.35 + uv.y * 0.85 - 0.1, 0.0, 1.0) * 3.0;
    fc = t < 1.0 ? mix(uFillA.rgb, uFillB.rgb, t) : t < 2.0 ? mix(uFillB.rgb, uFillC.rgb, t - 1.0) : mix(uFillC.rgb, uFillD.rgb, t - 2.0);
  }
  // ダイヤ柄（カット面）
  vec2 dp = pos / (s * 0.3);
  vec2 r = vec2(dp.x + dp.y, dp.x - dp.y) * 0.5;
  vec2 cell = floor(r);
  vec2 f = fract(r);
  float checker = mod(cell.x + cell.y, 2.0);
  float facet = (f.y - f.x);
  fc *= 1.0 + (checker - 0.5) * 0.22 + facet * 0.1;
  // ぷっくり陰影
  float fx = TB(q + e.xy).r - TB(q - e.xy).r;
  float fy = TB(q + e.yx).r - TB(q - e.yx).r;
  vec3 nf = normalize(vec3(-fx * 2.2, -fy * 2.2, 0.5));
  float dF = clamp(dot(nf, L), 0.0, 1.0);
  float sF = pow(clamp(dot(reflect(-L, nf), vec3(0.0, 0.0, 1.0)), 0.0, 1.0), 26.0);
  fc = fc * (0.62 + 0.55 * dF) + sF * 0.75;
  // 縁の内側の光
  float inner = smoothstep(0.95, 0.55, bl.r);
  fc = mix(fc, vec3(1.0, 0.94, 1.0), inner * 0.42);
  fc += band * 0.5;
  over(P, A, fc, fill);

  fragColor = vec4(P, A);
}
