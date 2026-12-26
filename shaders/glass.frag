#version 460 core
#include <flutter/runtime_effect.glsl>

// 리퀴드 글래스.
//
// 뒤에 있는 화면을 볼록한 유리판을 통해 보는 것처럼 굴절시킵니다. 가운데는 평평해서
// 그대로 비치고, 가장자리로 갈수록 휘어지며 안쪽 풍경을 끌어옵니다. 가장자리에는
// 빛이 맺히고, 아주 약한 색 번짐이 더해집니다.

precision highp float;

uniform vec2 uSize;      // 뒤 화면의 크기. 엔진이 채웁니다.
uniform vec2 uCenter;    // 유리의 중심(px)
uniform vec2 uHalf;      // 유리의 절반 크기(px)
uniform float uRadius;   // 모서리 반지름(px)
uniform float uBevel;    // 휘어지는 가장자리의 폭(px)
uniform float uBend;     // 가장 많이 휘는 거리(px)
uniform float uScale;    // 화면 배율
uniform float uLight;    // 가장자리 빛의 세기
uniform vec4 uTint;      // 유리의 색(알파는 섞는 정도)

uniform sampler2D uBackdrop;

out vec4 fragColor;

float roundedBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// OpenGL에서도 뒤집지 않습니다. Flutter 3.47부터는 엔진이 뒤 화면을 위에서 아래로
// 담아 주므로, 문서에 적힌 대로 뒤집으면 엉뚱한 곳이 비칩니다.
vec3 look(vec2 at) {
  return texture(uBackdrop, clamp(at / uSize, vec2(0.0), vec2(1.0))).rgb;
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 p = frag - uCenter;
  float d = roundedBox(p, uHalf, uRadius);

  // 바깥을 향하는 방향.
  float e = 0.75;
  vec2 n = vec2(
      roundedBox(p + vec2(e, 0.0), uHalf, uRadius) - roundedBox(p - vec2(e, 0.0), uHalf, uRadius),
      roundedBox(p + vec2(0.0, e), uHalf, uRadius) - roundedBox(p - vec2(0.0, e), uHalf, uRadius));
  float nl = length(n);
  n = nl > 0.0001 ? n / nl : vec2(0.0);

  // 가장자리의 단면을 사분원으로 보고 휘어지는 정도를 구합니다.
  float t = clamp(1.0 + d / uBevel, 0.0, 1.0);
  float bend = 1.0 - sqrt(max(0.0, 1.0 - t * t));
  vec2 shift = -n * bend * uBend;

  float fringe = 0.045 * bend;
  vec3 color;
  color.r = look(frag + shift * (1.0 - fringe)).r;
  color.g = look(frag + shift).g;
  color.b = look(frag + shift * (1.0 + fringe)).b;

  // 유리를 지나며 색이 조금 진해집니다.
  const vec3 luma = vec3(0.299, 0.587, 0.114);
  float gray = dot(color, luma);
  color = mix(vec3(gray), color, 1.22);

  // 위에 얹은 글자가 언제나 읽히도록 밝기를 한쪽으로 모읍니다. 밝은 유리는 어두운
  // 풍경을 들어 올리고 어두운 유리는 밝은 풍경을 가라앉히되, 색은 남깁니다.
  gray = dot(color, luma);
  vec3 lifted = color + max(0.0, 0.72 - gray) * 0.88;
  vec3 sunk = color * min(1.0, 0.34 / max(gray, 0.001));
  color = mix(sunk, lifted, step(0.5, dot(uTint.rgb, luma)));
  color = mix(color, uTint.rgb, uTint.a);

  // 왼쪽 위에서 비치는 빛과 그 반대편에 맺히는 빛.
  float edge = smoothstep(-2.2 * uScale, -0.2 * uScale, d);
  float facing = dot(n, normalize(vec2(-0.55, -0.83)));
  float rim = edge * (0.30 + 0.70 * pow(abs(facing), 1.6));
  float sheen = smoothstep(0.35, 1.0, t) * max(facing, 0.0) * 0.12;
  color += (rim * 0.62 + sheen) * uLight;

  // 유리 바깥은 원래 풍경 그대로 둡니다.
  fragColor = vec4(d > 1.0 ? look(frag) : clamp(color, 0.0, 1.0), 1.0);
}
