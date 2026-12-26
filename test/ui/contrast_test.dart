import 'package:allclearer/app/ui/design/tokens.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG의 명암비. 본문은 4.5 이상이어야 누구나 읽을 수 있습니다.
double contrast(Color a, Color b) {
  final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
  return x > y ? x / y : y / x;
}

void main() {
  for (final colors in [AppColors.light, AppColors.dark]) {
    final name = colors.brightness.name;

    test('$name 화면의 글자는 어느 면 위에서나 읽힌다', () {
      for (final under in [colors.background, colors.surface, colors.raised]) {
        expect(contrast(colors.text, under), greaterThan(12));
        expect(contrast(colors.textDim, under), greaterThan(4.5));
        expect(contrast(colors.textFaint, under), greaterThan(4.3));
        for (final signal in [
          colors.accent,
          colors.ready,
          colors.warn,
          colors.danger,
        ]) {
          expect(contrast(signal, under), greaterThan(4.5));
        }
      }
    });
  }

  test('검은 버튼과 흰 버튼의 글자', () {
    for (final colors in [AppColors.light, AppColors.dark]) {
      expect(contrast(colors.background, colors.text), greaterThan(12));
    }
  });
}
