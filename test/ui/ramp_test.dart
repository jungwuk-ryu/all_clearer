import 'dart:io';
import 'dart:ui' as ui;

import 'package:allclearer/app/ui/design/ramp.dart';
import 'package:allclearer/app/ui/design/shaders.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

const _size = 64;

Future<Uint8List> _draw(WidgetTester tester, ui.Shader shader) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(const Color(0xFF204060), BlendMode.src)
    // 놓인 자리가 바뀌어도 색은 도형을 따라가야 합니다.
    ..translate(4, 6);
  canvas.drawRect(
      const Rect.fromLTWH(0, 0, 56, 52), Paint()..shader = shader);
  final picture = recorder.endRecording();
  return (await tester.runAsync(() async {
    final image = await picture.toImage(_size, _size);
    final data = await image.toByteData();
    return data!.buffer.asUint8List();
  }))!;
}

void main() {
  const a = Color(0xFF22D3F5), b = Color(0x804F6BF0);
  const c = Color(0x00FFFFFF), d = Color(0xFFE6A3B3);
  final cases = <String, (List<Color>, List<double>?)>{
    '두 색': ([a, b], null),
    '두 색, 사라지는 끝': ([a, c], [0, .55]),
    '세 색': ([a, b, d], [0, .4, 1]),
    '네 색, 고르게': ([a, b, c, d], null),
    '네 색, 끝이 비는': ([d, b, a, b], [.1, .3, .62, .9]),
  };

  for (final MapEntry(key: name, value: (colors, stops)) in cases.entries) {
    testWidgets('Flutter의 그러데이션과 같은 색을 칠한다: $name', (tester) async {
      await tester.runAsync(AppShaders.load);
      expect(AppShaders.gradient, isNotNull);
      final even = [
        for (var i = 0; i < colors.length; i++) i / (colors.length - 1)
      ];
      const from = Offset(6, 40), to = Offset(50, 8), center = Offset(26, 24);
      for (final (mine, theirs) in [
        (
          Ramp.linear(from, to, colors, stops),
          ui.Gradient.linear(from, to, colors, stops ?? even),
        ),
        (
          Ramp.radial(center, 22, colors, stops),
          ui.Gradient.radial(center, 22, colors, stops ?? even),
        ),
      ]) {
        expect(mine, isA<ui.FragmentShader>());
        final x = await _draw(tester, mine);
        final y = await _draw(tester, theirs);
        var worst = 0;
        for (var i = 0; i < x.length; i++) {
          final gap = (x[i] - y[i]).abs();
          if (gap > worst) worst = gap;
        }
        expect(worst, lessThanOrEqualTo(3));
      }
    });
  }

  testWidgets('상자를 꾸밀 때도 같은 자리에 칠한다', (tester) async {
    await tester.runAsync(AppShaders.load);
    const rect = Rect.fromLTWH(3, 5, 40, 30);
    const colors = [a, b, d];
    final x = await _draw(
        tester,
        const RampGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ).createShader(rect));
    final y = await _draw(
        tester,
        const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ).createShader(rect));
    for (var i = 0; i < x.length; i++) {
      expect((x[i] - y[i]).abs(), lessThanOrEqualTo(3));
    }
  });

  testWidgets('아이폰에서는 Flutter가 직접 칠한다', (tester) async {
    await tester.runAsync(AppShaders.load);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final shader = Ramp.linear(Offset.zero, const Offset(10, 0), [a, b, d]);
    debugDefaultTargetPlatformOverride = null;
    expect(shader, isA<ui.Gradient>());
  });

  // 그 문제는 에뮬레이터나 특정 기기에서만 드러나므로, 섞여 들어오면 여기서 막습니다.
  test('앱에서는 Flutter의 그러데이션을 직접 쓰지 않는다', () {
    final direct = RegExp(
        r'\bui\.Gradient\.|\b(?:Linear|Radial|Sweep)Gradient\(');
    final found = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.endsWith('design/ramp.dart'))
          for (final (i, line) in file.readAsLinesSync().indexed)
            if (direct.hasMatch(line)) '${file.path}:${i + 1}',
    ];
    expect(found, isEmpty);
  }, testOn: 'vm');
}
