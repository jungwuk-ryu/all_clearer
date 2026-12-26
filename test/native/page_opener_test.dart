@TestOn('vm')
library;

import 'dart:io';

import 'package:allclearer/app/platform/page_opener.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.jungwuk.allclearer/native');
  final link = Uri.parse('https://ticket.melon.com/performance?id=1');
  final calls = <MethodCall>[];
  Object? answer;

  setUp(() {
    calls.clear();
    answer = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return answer;
    });
  });

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('안드로이드에서는 네이티브 코드가 페이지를 연다', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final pages = PageOpener();
    expect(pages.canSplit, isFalse);
    await pages.prepare();
    expect(pages.canSplit, isTrue);

    expect(await pages.open(link, follow: true), isTrue);
    expect(calls.last.method, 'page.open');
    expect(calls.last.arguments,
        {'url': '$link', 'follow': true, 'beside': false});

    answer = false;
    expect(await pages.open(link), isFalse);
  });

  test('다른 곳에서는 화면을 나누지 않고, 열지 못해도 멈추지 않는다', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final pages = PageOpener();
    await pages.prepare();
    expect(pages.canSplit, isFalse);
    expect(await pages.open(link), isFalse);
    expect(calls, isEmpty);
  });

  test('페이지를 새 작업으로 먼저 열고, 그다음에 작은 창이 된다', () {
    final code = File(
            'android/app/src/main/kotlin/com/jungwuk/allclearer/PageOpener.kt')
        .readAsStringSync();
    final start = code.indexOf('activity.startActivity(page)');
    expect(start, greaterThan(0));
    expect(code.indexOf('addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)'),
        inInclusiveRange(0, start));
    expect(code.indexOf('pip.enter()'), greaterThan(start));
  });
}
