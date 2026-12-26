import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'shaders.dart';

/// 색이 이어지는 칠. 앱에서는 Flutter의 그러데이션 대신 이것만 씁니다.
///
/// OpenGL로 그릴 수 있는 기기에서는 `gradient.frag`로 칠합니다. 까닭은 그 파일에
/// 적었습니다. 색은 넷까지 넣을 수 있고, `Paint.color`의 투명도는 먹지 않으므로 색에
/// 직접 넣어야 합니다.
abstract final class Ramp {
  static ui.Shader linear(Offset from, Offset to, List<Color> colors,
      [List<double>? stops]) {
    final program = _program;
    if (program == null) return ui.Gradient.linear(from, to, colors, _fill(colors, stops));
    final way = to - from;
    final length = way.distanceSquared;
    final axis = length == 0 ? Offset.zero : way / length;
    return _paint(program, from, axis, false, colors, stops);
  }

  static ui.Shader radial(Offset center, double radius, List<Color> colors,
      [List<double>? stops]) {
    final program = _program;
    if (program == null) {
      return ui.Gradient.radial(center, radius, colors, _fill(colors, stops));
    }
    final axis = Offset(radius <= 0 ? 0 : 1 / radius, 0);
    return _paint(program, center, axis, true, colors, stops);
  }

  /// 메탈과 브라우저는 스스로 잘 칠합니다.
  static ui.FragmentProgram? get _program => kIsWeb ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS
      ? null
      : AppShaders.gradient;

  static List<double> _fill(List<Color> colors, List<double>? stops) =>
      stops ??
      [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)];

  static ui.Shader _paint(ui.FragmentProgram program, Offset from, Offset axis,
      bool round, List<Color> colors, List<double>? stops) {
    assert(colors.length >= 2 && colors.length <= 4);
    assert(stops == null || stops.length == colors.length);
    final at = _fill(colors, stops);
    final shader = program.fragmentShader()
      ..setFloat(0, from.dx)
      ..setFloat(1, from.dy)
      ..setFloat(2, axis.dx)
      ..setFloat(3, axis.dy)
      ..setFloat(4, round ? 1 : 0);
    for (var i = 0; i < 4; i++) {
      // 모자라는 자리는 마지막 색으로 채웁니다.
      final n = i < colors.length ? i : colors.length - 1;
      final color = colors[n];
      shader
        ..setFloat(5 + i, at[n])
        ..setFloat(9 + i * 4, color.r)
        ..setFloat(10 + i * 4, color.g)
        ..setFloat(11 + i * 4, color.b)
        ..setFloat(12 + i * 4, color.a);
    }
    return shader;
  }
}

/// 상자를 꾸밀 때 쓰는 [Ramp].
class RampGradient extends LinearGradient {
  const RampGradient({
    super.begin,
    super.end,
    required super.colors,
    super.stops,
  });

  @override
  ui.Shader createShader(Rect rect, {TextDirection? textDirection}) =>
      Ramp.linear(
        begin.resolve(textDirection).withinRect(rect),
        end.resolve(textDirection).withinRect(rect),
        colors,
        stops,
      );
}
