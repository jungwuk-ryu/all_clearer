import 'package:flutter/foundation.dart';

import 'native_channel.dart';

/// 다른 앱에서 보내온 글. 공유 메뉴와 글을 고르면 나오는 메뉴로 들어옵니다.
class Inbox {
  /// 아직 열어 보지 않은 글.
  final ValueNotifier<String?> text = ValueNotifier(null);

  /// 다른 앱에서 글을 보낼 수 있는지. 지금은 안드로이드뿐입니다.
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> prepare() async {
    if (!isSupported) return;
    NativeChannel.listen('inbox.arrived', (_) => _take());
    await _take();
  }

  Future<void> _take() async {
    final sent = await NativeChannel.call<String>('inbox.take');
    if (sent != null) text.value = sent;
  }
}
