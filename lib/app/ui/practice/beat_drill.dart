import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

import '../../core/cue/cue_plan.dart';
import '../../core/cue/outputs.dart';
import '../../core/timing/countdown.dart';
import '../../core/timing/tap_profile.dart';
import '../../services/services.dart';
import '../../services/spotlight.dart';

/// "둘, 하나, 지금!"을 여러 번 되풀이하며 손끝의 버릇을 잽니다.
///
/// 실전에서 누르는 상황과 똑같이 마지막 두 박을 듣고 한 번만 누르게 합니다. 계속
/// 두드리게 하면 재기는 쉽지만, 실전과 버릇이 달라집니다.
class BeatDrill extends ChangeNotifier implements Countdown, Performer {
  BeatDrill(this.services, {this.rounds = 8});

  final AppServices services;
  final int rounds;

  static const _gapUs = 3000000;
  static const _score = [
    Cue(-2000000, CueKind.beat),
    Cue(-1500000, CueKind.half),
    Cue(-1000000, CueKind.beat),
    Cue(-500000, CueKind.half),
    Cue(0, CueKind.go),
  ];

  Timer? _timer;
  int _round = 0;

  /// 지금 몇 번째 판인지(0부터).
  int get round => _round;

  bool _running = false;
  bool get isRunning => _running;

  int _beatAtUs = 0;
  bool _nextBooked = false;
  final Map<int, TapSample> _taps = {};
  final Map<int, int> _downs = {};

  /// 지금까지 누른 기록. 박자를 놓친 판은 빠집니다.
  List<TapSample> get taps => [for (final e in _taps.entries) e.value];

  @override
  int leftUs(int monoUs) => _beatAtUs - monoUs;

  @override
  int beatLeftUs(int monoUs) => _beatAtUs - monoUs;

  @override
  int clockUs(int monoUs) => monoUs;

  Future<void> start() async {
    final settings = services.store.settings;
    _timer?.cancel();
    _taps.clear();
    _downs.clear();
    _round = 0;
    _nextBooked = false;
    services.cues.disarm();
    services.spotlight.take(this);
    if (settings.sound) {
      await services.cues.openSound(this, settings.soundTheme);
    }
    if (_disposed) {
      services.cues.closeSound(this);
      return;
    }
    _running = true;
    _beatAtUs = services.clock.nowUs() + 3400000;
    _book(_beatAtUs);
    services.keepAwake(true);
    _timer = Timer.periodic(const Duration(milliseconds: 30), (_) => _tick());
    notifyListeners();
  }

  void _book(int beatAtUs) {
    final settings = services.store.settings;
    final cues = <TimedCue>[
      for (final cue in _score)
        (atUs: beatAtUs + cue.offsetUs, kind: cue.kind),
    ];
    if (settings.sound) services.cues.sound.schedule(cues);
    if (settings.haptics) services.cues.haptics.schedule(cues);
  }

  void _tick() {
    final since = services.clock.nowUs() - _beatAtUs;
    if (services.store.settings.sound && since < 0) {
      services.cues.sound.refresh();
    }
    final last = _round + 1 >= rounds;
    // 마지막 신호의 여운이 끝난 뒤, 다음 판을 넉넉히 앞서 예약합니다.
    if (!last && !_nextBooked && since > 420000) {
      _nextBooked = true;
      _book(_beatAtUs + _gapUs);
    }
    if (since < 900000) return;
    if (last) {
      _finish();
      return;
    }
    _round++;
    _nextBooked = false;
    _beatAtUs += _gapUs;
    notifyListeners();
  }

  void pointerDown(PointerDownEvent event) {
    if (_running) _downs[event.pointer] = services.pointers.read(event.timeStamp);
  }

  void pointerUp(PointerUpEvent event) {
    final down = _downs.remove(event.pointer);
    if (!_running || down == null) return;
    // 박자에서 너무 먼 탭은 실수로 봅니다. 한 판에 한 번만 셉니다.
    if ((down - _beatAtUs).abs() > 600000 || _taps.containsKey(_round)) return;
    final up = services.pointers.read(event.timeStamp);
    _taps[_round] =
        TapSample(downUs: down - _beatAtUs, upUs: up - _beatAtUs);
    notifyListeners();
  }

  void _finish() {
    _stop();
    notifyListeners();
  }

  void _stop() {
    if (!_running) return;
    _running = false;
    _timer?.cancel();
    _timer = null;
    services.cues.sound.cancel();
    services.cues.haptics.cancel();
    services.cues.closeSound(this);
    services.keepAwake(false);
    services.spotlight.leave(this);
  }

  /// 연습은 이어서 하지 않습니다.
  @override
  void onSpotlight() {}

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _stop();
    services.spotlight.leave(this);
    super.dispose();
  }
}
