import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import '../core/cue/cue_plan.dart';
import '../core/cue/outputs.dart';
import '../core/time/monotonic_clock.dart';

HapticOutput createHapticOutput() => WebHaptics();

/// 안드로이드 크롬에서만 동작합니다. 사파리는 웹 진동을 지원하지 않습니다.
class WebHaptics implements HapticOutput {
  final List<Timer> _timers = [];

  @override
  bool get isAvailable =>
      web.window.navigator.has('vibrate') &&
      web.window.navigator.maxTouchPoints > 0;

  @override
  void schedule(List<TimedCue> cues) {
    cancel();
    if (!isAvailable) return;
    final clock = MonotonicClock.instance;
    final now = clock.nowUs();
    for (final cue in cues) {
      _timers.add(Timer(Duration(microseconds: cue.atUs - now), () {
        // 뒤로 간 탭에서 밀려 있던 것들이 돌아오는 순간 한꺼번에 울리지 않게 합니다.
        if (clock.nowUs() - cue.atUs < 100000) play(cue.kind);
      }));
    }
  }

  @override
  void cancel() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
  }

  @override
  void play(CueKind kind) {
    if (!isAvailable) return;
    final ms = switch (kind) {
      CueKind.tick => 12,
      CueKind.half => 10,
      CueKind.beat => 35,
      CueKind.go => 260,
    };
    web.window.navigator.vibrate(ms.toJS);
  }
}
