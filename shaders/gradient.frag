#version 460 core
#include <flutter/runtime_effect.glsl>

// 색이 이어지는 칠.
//
// Flutter가 스스로 칠하는 그러데이션은 OpenGL에서 색의 자리를 반복문으로 찾습니다.
// SwiftShader가 그 반복문을 잘못 실행해, 색이 바뀌는 자리에 점선이 찍히거나 앱이
// 죽습니다. 안드로이드 에뮬레이터와 구글 플레이의 시험 기기가 이 드라이버를 씁니다.
// https://github.com/flutter/flutter/issues/197912
//
// 여기서는 반복문도 분기도 없이, 이웃한 색을 차례로 섞습니다.

precision highp float;

uniform vec2 uFrom;    // 시작점. 원형이면 가운데
uniform vec2 uAxis;    // 방향 ÷ 길이². 원형이면 (1 ÷ 반지름, 0)
uniform float uRound;  // 원형이면 1, 아니면 0
uniform vec4 uStops;
uniform vec4 uA;
uniform vec4 uB;
uniform vec4 uC;
uniform vec4 uD;

out vec4 fragColor;

void main() {
  vec2 p = FlutterFragCoord().xy - uFrom;
  float t = mix(dot(p, uAxis), length(p) * uAxis.x, uRound);
  vec3 gap = max(uStops.yzw - uStops.xyz, vec3(1e-5));
  vec3 ratio = clamp((t - uStops.xyz) / gap, 0.0, 1.0);
  vec4 color = mix(mix(mix(uA, uB, ratio.x), uC, ratio.y), uD, ratio.z);
  fragColor = vec4(color.rgb * color.a, color.a);
}
