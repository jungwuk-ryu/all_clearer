import '../core/cue/cue_plan.dart';
import '../core/cue/outputs.dart';
import '../core/time/monotonic_clock.dart';
import 'native_channel.dart';

HapticOutput createHapticOutput() => NativeHaptics();

class NativeHaptics implements HapticOutput {
  @override
  bool get isAvailable => NativeChannel.isAvailable;

  @override
  void schedule(List<TimedCue> cues) {
    if (!isAvailable) return;
    // 네이티브와 시계를 공유하지 못하는 기기를 위해 "지금"도 함께 보냅니다.
    NativeChannel.call<void>('haptics.schedule', {
      'now': MonotonicClock.instance.nowUs(),
      'sharedClock': MonotonicClock.instance.isNative,
      'at': [for (final c in cues) c.atUs],
      'kind': [for (final c in cues) c.kind.index],
    });
  }

  @override
  void cancel() => NativeChannel.call<void>('haptics.cancel');

  @override
  void play(CueKind kind) =>
      NativeChannel.call<void>('haptics.play', {'kind': kind.index});
}
