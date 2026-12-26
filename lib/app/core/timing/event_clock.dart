import 'dart:math' as math;

import '../time/monotonic_clock.dart';

/// 엔진이 적어 준 시각(터치, 화면 주기)을 앱의 단조 시계로 옮깁니다.
///
/// 터치 이벤트는 다음 화면 주기까지 기다렸다가 전달되므로, 이벤트를 받은 시각을 쓰면
/// 수 ms~십수 ms씩 늦고 들쭉날쭉합니다. 대신 이벤트에 적힌 하드웨어 시각을 씁니다.
/// 두 시계의 차이는 지금까지 본 가장 빠른 전달에서 구합니다.
class EventClock {
  EventClock(this._clock);

  final MonotonicClock _clock;
  int? _offsetUs;

  int read(Duration timeStamp) {
    final now = _clock.nowUs();
    final stamp = timeStamp.inMicroseconds;
    if (stamp <= 0) return now;
    final observed = now - stamp;
    final known = _offsetUs;
    // 기기가 잠들었다 깨면 차이가 바뀌므로 크게 다르면 새로 잡습니다.
    _offsetUs = known == null || (observed - known).abs() > 200000
        ? observed
        : math.min(known, observed);
    return stamp + _offsetUs!;
  }
}
