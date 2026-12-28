import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 네이티브 코드(Kotlin·Swift)와 이야기하는 통로.
///
/// 시각은 모두 앱의 단조 시계(마이크로초)로 주고받습니다. 안드로이드의
/// `elapsedRealtimeNanos`, iOS의 `CLOCK_MONOTONIC_RAW`와 같은 시계라서 전달하는 데
/// 걸린 시간과 상관없이 같은 순간을 가리킵니다.
abstract final class NativeChannel {
  static const _channel = MethodChannel('com.jungwuk.allclearer/native');

  static bool get isAvailable =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// 실패해도 앱이 멈출 일은 아니므로 null로 돌려줍니다.
  static Future<T?> call<T>(String method, [Object? arguments]) async {
    if (!isAvailable) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (e) {
      debugPrint('native $method: $e');
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static final _listeners = <String, void Function(Object? data)>{};

  /// 네이티브 쪽에서 [method]를 부르면 알려줍니다.
  static void listen(String method, void Function(Object? data) on) {
    if (!isAvailable) return;
    _listeners[method] = on;
    _channel.setMethodCallHandler(
        (call) async => _listeners[call.method]?.call(call.arguments));
  }
}
