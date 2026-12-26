#version 460 core
#include <flutter/runtime_effect.glsl>

// 오픈을 기다리는 지평선.
//
// 화면을 가로지르는 선이 곧 오픈의 순간입니다. 시간이 가까워질수록 선 너머의 빛이
// 차오르고, 열리는 순간 화면 가득 해가 뜹니다.

precision highp float;

uniform vec2 uSize;
uniform float uTime;    // 초
uniform float uLine;    // 선의 높이(0~1)
uniform float uEnergy;  // 빛의 세기(0~1)
uniform float uFlood;   // 열린 뒤 차오르는 정도(0~1)
uniform vec3 uInk;      // 바탕색

out vec4 fragColor;

vec3 beam(float x) {
  const vec3 a = vec3(0.133, 0.827, 0.961);
  const vec3 b = vec3(0.310, 0.420, 0.941);
  const vec3 c = vec3(0.545, 0.424, 0.949);
  const vec3 d = vec3(0.900, 0.640, 0.700);
  x = clamp(x, 0.0, 1.0) * 3.0;
  if (x < 1.0) return mix(a, b, smoothstep(0.0, 1.0, x));
  if (x < 2.0) return mix(b, c, smoothstep(0.0, 1.0, x - 1.0));
  return mix(c, d, smoothstep(0.0, 1.0, x - 2.0));
}

float hash(vec2 p) {
  vec3 q = fract(vec3(p.xyx) * 0.1031);
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 p = frag / uSize;
  float d = p.y - uLine;

  // 빛이 천천히 일렁입니다.
  float sway = 0.035 * sin(uTime * 0.31 + p.y * 2.6)
             + 0.020 * sin(uTime * 0.53 - p.y * 5.1);
  vec3 color = beam(p.x + sway);

  float cx = p.x - 0.5 + 0.03 * sin(uTime * 0.17);
  float spread = mix(0.26, 0.62, uEnergy);
  float dome = exp(-cx * cx / (2.0 * spread * spread));

  float reach = mix(0.07, 0.58, uEnergy) * (0.30 + 0.70 * dome);
  float above = exp(-pow(max(-d, 0.0) / reach, 1.18));
  float below = exp(-max(d, 0.0) / (0.045 + 0.10 * uEnergy)) * 0.50;
  float light = (d < 0.0 ? above : below)
              * (0.30 + 0.70 * dome) * mix(0.34, 0.92, uEnergy);

  vec3 result = uInk * (1.0 - 0.75 * light) + color * light;

  // 선 자체는 가늘고 밝습니다.
  float px = abs(frag.y - uLine * uSize.y);
  float core = exp(-px * px / (2.4 + 3.0 * uEnergy))
             * smoothstep(0.62, 0.10, abs(p.x - 0.5));
  result += mix(color, vec3(1.0), 0.62) * core * mix(0.42, 0.95, uEnergy);

  // 해가 뜹니다.
  if (uFlood > 0.0) {
    vec3 dawn = mix(color, vec3(1.0), 0.18 + 0.20 * dome * (1.0 - p.y));
    float rise = smoothstep(0.0, 1.0, uFlood * 1.7 - abs(d) * 0.8);
    result = mix(result, dawn, rise * 0.94);
  }

  // 어두운 그러데이션에 띠가 생기지 않도록 아주 옅은 입자를 섞습니다.
  result += (hash(frag) - 0.5) / 160.0;
  fragColor = vec4(clamp(result, 0.0, 1.0), 1.0);
}
