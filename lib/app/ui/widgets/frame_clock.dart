import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../core/time/monotonic_clock.dart';
import '../../core/timing/event_clock.dart';

/// 지금 그리는 화면이 실제로 눈에 보일 순간을 매 프레임 알려줍니다.
///
/// 화면은 그리기 시작한 뒤 두 주기쯤 지나서야 켜집니다. 그만큼 앞서 그려 두지 않으면
/// 숫자와 공이 소리보다 늘 한 발짝 늦습니다.
class FrameClock extends ChangeNotifier {
  FrameClock(TickerProvider vsync, this._clock) : _events = EventClock(_clock) {
    _nowUs = _clock.nowUs();
    _ticker = vsync.createTicker(_tick);
  }

  final MonotonicClock _clock;
  final EventClock _events;
  late final Ticker _ticker;
  late int _nowUs;
  int _leadUs = 33000;

  /// 이 프레임이 화면에 켜지는 단조 시각.
  int get nowUs => _nowUs;

  // 듣는 쪽이 있을 때만 화면을 돌립니다.
  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (_ticker.isActive) return;
    _nowUs = _clock.nowUs() + _leadUs;
    _ticker.start();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) _ticker.stop();
  }

  /// 화면 주사율이 다르면 앞서 그릴 시간도 달라집니다.
  set refreshRate(double hz) =>
      _leadUs = (2e6 / (hz.isFinite && hz > 20 ? hz : 60)).round();

  void _tick(Duration _) {
    final vsync = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    _nowUs = _events.read(vsync) + _leadUs;
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

/// [FrameClock]을 쓰는 화면의 공통 준비.
mixin FrameClockMixin<T extends StatefulWidget>
    on State<T>, TickerProviderStateMixin<T> {
  MonotonicClock get frameSource;

  late final FrameClock frame = FrameClock(this, frameSource);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    frame.refreshRate = View.of(context).display.refreshRate;
  }

  @override
  void dispose() {
    frame.dispose();
    super.dispose();
  }
}
