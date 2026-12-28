import 'dart:async';

import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../data/ticket.dart';
import '../privates/my_ad_unit_ids.dart';

/// 앱을 켤 때 나오는 광고.
///
/// 광고는 앱을 유지하는 힘이지만, 오픈 직전에 화면을 가리면 표를 놓칩니다. 그래서
/// 중요한 순간에는 절대 띄우지 않습니다. 규칙은 [canShow]에 모아 두었습니다.
class AdService {
  final AdUnitIds _unitIds = MyAdUnitIds();
  bool _initialized = false;

  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// 오픈 30분 전부터는 어떤 광고도 띄우지 않습니다.
  static const quietBefore = Duration(minutes: 30);

  /// 이보다 늦게 도착한 광고는 버립니다. 그때쯤이면 이미 무언가를 하는 중입니다.
  static const tooLate = Duration(seconds: 5);

  /// 광고를 띄워도 되는지. [fromElsewhere]는 알림을 눌렀거나 다른 앱에서 글을 보내
  /// 들어왔다는 뜻입니다.
  static bool canShow({
    required List<Ticket> tickets,
    required int nowUs,
    required bool firstLaunch,
    required bool fromElsewhere,
    required bool busy,
  }) {
    if (firstLaunch || fromElsewhere || busy) return false;
    for (final ticket in tickets) {
      // 매시나 매분 열리는 시계까지 치면 광고를 띄울 틈이 없습니다.
      if (!ticket.opening.remindable) continue;
      // 막 열린 티켓도 아직 싸우는 중일 수 있습니다.
      final next = ticket.opening.nextUs(nowUs - quietBefore.inMicroseconds);
      if (next == null) continue;
      if ((next - nowUs).abs() < quietBefore.inMicroseconds) return false;
    }
    return true;
  }

  /// [stillOk]는 광고를 받아오는 사이에 상황이 바뀌었는지 다시 확인합니다.
  Future<void> showAppOpen({required bool Function() stillOk}) async {
    if (!isSupported) return;
    try {
      if (!_initialized) {
        if (!await _askTracking()) return;
        await MobileAds.instance.initialize();
        _initialized = true;
      }
      final waited = Stopwatch()..start();
      await AppOpenAd.load(
        adUnitId: _unitIds.getAppOpenAdId(),
        request: const AdRequest(),
        adLoadCallback: AppOpenAdLoadCallback(
          onAdLoaded: (ad) {
            if (waited.elapsed < tooLate && stillOk()) {
              ad.show();
            } else {
              ad.dispose();
            }
          },
          onAdFailedToLoad: (error) => debugPrint('ad: $error'),
        ),
      );
    } catch (error) {
      debugPrint('ad: $error');
    }
  }

  /// iOS의 추적 허용 창. 답을 받기 전에는 광고를 요청하지 않습니다.
  Future<bool> _askTracking() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return true;
    // 화면이 완전히 뜬 다음에 물어야 창이 나타납니다.
    await Future<void>.delayed(const Duration(seconds: 1));
    var status = await AppTrackingTransparency.trackingAuthorizationStatus;
    if (status == TrackingStatus.notDetermined) {
      status = await AppTrackingTransparency.requestTrackingAuthorization();
    }
    return status != TrackingStatus.notDetermined;
  }
}

abstract class AdUnitIds {
  String getAppOpenAdId();
}
