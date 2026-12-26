import '../core/time/monotonic_clock.dart';
import 'audio_tap.dart';

AudioTap createAudioTap(MonotonicClock clock, int Function() engineUs) =>
    const _NoTap();

class _NoTap implements AudioTap {
  const _NoTap();

  @override
  int? get offsetUs => null;

  @override
  void attach() {}

  @override
  void detach() {}
}
