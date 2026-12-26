import '../time/clock_fix.dart';

/// 화면이 시간을 읽는 창구. 단조 시각을 주면 남은 시간을 돌려줍니다.
abstract interface class Countdown {
  /// 오픈까지 남은 시간(µs).
  int leftUs(int monoUs);

  /// 누르라는 신호까지 남은 시간(µs).
  int beatLeftUs(int monoUs);

  /// 서버 시계가 가리키는 시각(epoch µs).
  int clockUs(int monoUs);
}

/// 신호 없이 시간만 보여주는 곳에서 씁니다.
class PlainCountdown implements Countdown {
  const PlainCountdown({required this.clock, required this.openUs});

  final ClockFix Function() clock;

  /// 지금(epoch µs)을 주면 다음 오픈 시각(epoch µs)을 돌려줍니다.
  final int Function(int nowUs) openUs;

  @override
  int leftUs(int monoUs) {
    final now = clockUs(monoUs);
    return openUs(now) - now;
  }

  @override
  int beatLeftUs(int monoUs) => leftUs(monoUs);

  @override
  int clockUs(int monoUs) => clock().timeAt(monoUs);
}
