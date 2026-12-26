import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';
import '../core/time/time_source.dart';

/// 오류 보고와 사용 통계. 없어도 앱은 똑같이 동작합니다.
class Telemetry {
  FirebaseAnalytics? _analytics;

  /// 첫 화면을 늦추지 않도록 앱이 뜬 뒤에 시작합니다.
  Future<void> start() async {
    try {
      await Firebase.initializeApp(
              options: DefaultFirebaseOptions.currentPlatform)
          .timeout(const Duration(seconds: 10));
      _analytics = FirebaseAnalytics.instance;
      if (kIsWeb || kDebugMode) return;
      final crashlytics = FirebaseCrashlytics.instance;
      FlutterError.onError = crashlytics.recordFlutterFatalError;
      PlatformDispatcher.instance.onError = (error, stack) {
        unawaited(crashlytics.recordError(error, stack, fatal: true));
        return true;
      };
    } catch (error) {
      debugPrint('telemetry: $error');
    }
  }

  void log(String name, [Map<String, Object>? parameters]) {
    final analytics = _analytics;
    if (analytics == null) return;
    unawaited(analytics
        .logEvent(name: name, parameters: parameters)
        .catchError((Object _) {}));
  }

  /// 카운트다운을 시작했습니다. 주소는 호스트만 남깁니다.
  void liveStarted(TimeSource source) => log('start_timer', {
        'ts': DateTime.now().millisecondsSinceEpoch,
        'uri': source is SiteSource ? source.host : source.key,
      });
}
