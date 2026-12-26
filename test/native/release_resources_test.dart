@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Android의 릴리스 빌드는 쓰이지 않아 보이는 리소스를 지웁니다. Dart에서 이름으로만
/// 부르는 것은 지키라고 적어 두지 않으면 사라지고, 그 사실은 스토어에 올린 앱에서야
/// 드러납니다.
void main() {
  const res = 'android/app/src/main/res';

  test('알림 아이콘은 릴리스 빌드에서도 남는다', () {
    final source = File('lib/app/services/reminders.dart').readAsStringSync();
    final names = RegExp(r"(?:AndroidInitializationSettings\(|icon:\s*)'(\w+)'")
        .allMatches(source)
        .map((m) => m[1]!)
        .toSet();
    expect(names, isNotEmpty);

    final keep = File('$res/raw/allclearer_keep.xml').readAsStringSync();
    final kept = RegExp(r'tools:keep="([^"]*)"')
        .firstMatch(keep)![1]!
        .split(',')
        .map((e) => e.trim());
    for (final name in names) {
      expect(kept, contains('@drawable/$name'));
      expect(File('$res/drawable/$name.xml').existsSync(), isTrue);
    }
  });
}
