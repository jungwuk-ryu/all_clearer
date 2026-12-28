import 'package:allclearer/app/platform/inbox.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('com.jungwuk.allclearer/native');

  /// 네이티브 쪽이 들고 있는 글.
  String? held;
  var asked = 0;

  setUp(() {
    held = null;
    asked = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'inbox.take') return null;
      asked++;
      final text = held;
      held = null;
      return text;
    });
  });

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  Future<void> arrive(String text) async {
    held = text;
    await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('inbox.arrived')),
        (_) {});
    await pumpEventQueue();
  }

  test('앱을 켠 글도, 켜 둔 동안 온 글도 받는다', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    held = '처음 온 글';
    final inbox = Inbox();
    await inbox.prepare();
    expect(inbox.text.value, '처음 온 글');

    inbox.text.value = null;
    await arrive('나중에 온 글');
    expect(inbox.text.value, '나중에 온 글');

    // 같은 글을 다시 보내도 새로 온 것으로 칩니다.
    inbox.text.value = null;
    await arrive('나중에 온 글');
    expect(inbox.text.value, '나중에 온 글');
  });

  test('아직 열어 보지 않은 글을 빈손으로 지우지 않는다', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    held = '처음 온 글';
    final inbox = Inbox();
    await inbox.prepare();
    await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('inbox.arrived')),
        (_) {});
    await pumpEventQueue();
    expect(asked, 2);
    expect(inbox.text.value, '처음 온 글');
  });

  test('아직 받을 수 없는 곳에서는 묻지도 않는다', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final inbox = Inbox();
    expect(inbox.isSupported, isFalse);
    await inbox.prepare();
    expect(asked, 0);
  });
}
