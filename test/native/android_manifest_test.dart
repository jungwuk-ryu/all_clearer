@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 여기 적힌 것이 바뀌면 안드로이드는 화면을 처음부터 다시 시작합니다. 그러면 세던
/// 카운트다운이 사라집니다. Flutter의 기본값에는 테마 색이 빠져 있어, 배경화면을 따라
/// 색이 바뀌는 순간 앱이 첫 화면으로 돌아갔습니다.
void main() {
  test('폰의 설정이 바뀌어도 세던 화면을 다시 시작하지 않는다', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final screen = manifest.substring(manifest.indexOf('".MainActivity"'));
    final endured = RegExp(r'android:configChanges="([^"]*)"')
        .firstMatch(screen)![1]!
        .split('|');
    expect(
        endured,
        containsAll([
          // 돌리기, 접고 펴기, 화면 나누기
          'orientation', 'screenLayout', 'screenSize', 'smallestScreenSize',
          'density',
          // 어두운 화면, 글자 크기, 언어
          'uiMode', 'fontScale', 'locale', 'layoutDirection',
          // 배경화면을 따라 바뀌는 테마 색
          'assetsPaths',
          // 키보드와 마우스, 다른 화면에 잇기
          'keyboard', 'keyboardHidden', 'navigation', 'touchscreen',
          'colorMode',
        ]));
    // 앱이 떠 있는 동안에는 굵은 글자를 새로 읽지 않습니다. 다시 시작해야 적용됩니다.
    expect(endured, isNot(contains('fontWeightAdjustment')));
  });
}
