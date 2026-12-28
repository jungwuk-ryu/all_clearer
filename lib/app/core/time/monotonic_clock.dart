import 'monotonic_clock_stub.dart'
    if (dart.library.ffi) 'monotonic_clock_ffi.dart';

/// 앱의 모든 시간 계산이 딛고 서는 단조 시계.
///
/// 기기의 벽시계(`DateTime.now()`)는 자동 시간 설정이 켜져 있어도 수십~수백 ms씩
/// 어긋나고, 동기화되는 순간 앞뒤로 튑니다. 올클러는 벽시계를 믿지 않고, 부팅 이후
/// 한 번도 멈추거나 되돌아가지 않는 시계 위에 "서버 시각 − 이 시계"라는 차이만
/// 얹어서 시간을 셉니다.
///
/// 값의 단위는 마이크로초이고, 절대값에는 의미가 없습니다(차이만 의미가 있습니다).
abstract class MonotonicClock {
  const MonotonicClock();

  /// 이 기기에서 쓸 수 있는 가장 좋은 단조 시계.
  static final MonotonicClock instance = createPlatformClock();

  int nowUs();

  /// 기기가 잠든 동안에도 계속 가는 시계인지.
  bool get survivesSleep;

  /// 네이티브 코드(PiP, 진동)나 다른 isolate와 같은 시계를 공유하는지.
  bool get isNative;
}

/// `Stopwatch` 기반 시계. 웹과, FFI를 쓸 수 없는 환경에서 씁니다.
///
/// 만든 때를 0으로 치므로 다른 isolate에서 만든 것과는 값이 다릅니다.
class StopwatchClock extends MonotonicClock {
  StopwatchClock() : _stopwatch = Stopwatch()..start();

  final Stopwatch _stopwatch;

  @override
  int nowUs() => _stopwatch.elapsedMicroseconds;

  @override
  bool get survivesSleep => false;

  @override
  bool get isNative => false;
}

/// 테스트와 화면 미리보기용 수동 시계.
class ManualClock extends MonotonicClock {
  ManualClock([this.us = 0]);

  int us;

  void advance(Duration d) => us += d.inMicroseconds;

  @override
  int nowUs() => us;

  @override
  bool get survivesSleep => true;

  @override
  bool get isNative => false;
}
