import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'native_channel.dart';

/// 예매 페이지처럼 앱 밖에 있는 곳을 엽니다.
class PageOpener {
  bool _canSplit = false;

  /// 화면을 나눠 바로 옆에 띄울 수 있는지. [prepare]가 끝난 뒤에 정해집니다.
  bool get canSplit => _canSplit;

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> prepare() async {
    if (!_isAndroid) return;
    _canSplit = await NativeChannel.call<bool>('page.canSplit') ?? false;
  }

  /// 열지 못했으면 false.
  ///
  /// [follow]면 카운트다운이 작은 창으로 따라가고, [beside]면 화면을 나눠 옆에
  /// 엽니다. 둘 다 앱 화면이 그대로 작은 창이 되는 안드로이드에서만 뜻이 있습니다.
  Future<bool> open(Uri link, {bool follow = false, bool beside = false}) async {
    if (_isAndroid) {
      final opened = await NativeChannel.call<bool>('page.open',
          {'url': '$link', 'follow': follow, 'beside': beside});
      if (opened != null) return opened;
    }
    return launchUrl(link, mode: LaunchMode.externalApplication)
        .catchError((Object _) => false);
  }
}
