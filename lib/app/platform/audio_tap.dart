import '../core/time/monotonic_clock.dart';
import 'audio_tap_stub.dart' if (dart.library.js_interop) 'audio_tap_web.dart';

/// 브라우저의 오디오 시계를 직접 들여다보는 장치.
///
/// 브라우저는 소리의 몇 번째 표본이 언제 스피커로 나갔는지 알려 줍니다. 화면을 그리느라
/// 바빠서 소리 묶음이 늦어지거나 빠져도 틀리지 않습니다. 다른 플랫폼에서는 아무 일도 하지
/// 않습니다.
abstract class AudioTap {
  factory AudioTap({
    required MonotonicClock clock,
    required int Function() engineUs,
  }) =>
      createAudioTap(clock, engineUs);

  /// 엔진 시간 `E`의 소리는 단조 시각 `E + offsetUs`에 들립니다. 모르면 null.
  int? get offsetUs;

  void attach();

  void detach();
}
