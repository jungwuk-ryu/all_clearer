import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/time/boundary_sampler.dart';
import '../core/time/clock_fix.dart';
import '../core/time/clock_service.dart';
import '../core/timing/countdown.dart';
import '../core/timing/golden_timing.dart';
import '../data/ticket.dart';
import '../platform/pip_output.dart';
import '../services/services.dart';

enum LivePhase {
  /// 1분 넘게 남음.
  far,

  /// 1분 안쪽.
  near,

  /// 마지막 10초. 박자를 탑니다.
  count,

  /// 방금 열림.
  open,

  /// 열린 뒤.
  after,
}

/// 티켓 한 장의 카운트다운.
///
/// 시계를 맞추고, 골든 타이밍을 계산하고, 신호를 예약하고, 작은 창에 알리는 일을 모두
/// 여기서 합니다. 화면은 이 객체에게 "지금 몇 초 남았어?"만 물어봅니다.
class LiveSession extends ChangeNotifier implements Countdown {
  LiveSession(this.services, this._ticket, {this.rehearsal = false})
      : _state = services.clocks.stateOf(_ticket.source);

  final AppServices services;

  ClockState _state;
  ClockState get state => _state;

  /// 오픈을 미리 겪어 보는 연습. 13초 뒤에 열리는 것으로 칩니다.
  final bool rehearsal;

  Ticket _ticket;
  Ticket get ticket => _ticket;

  late int _openUs;

  /// 서버 시계로 오픈하는 순간(epoch µs).
  int get openUs => _openUs;

  GoldenTiming _golden = const GoldenTiming.plain();
  GoldenTiming get golden => _golden;

  /// 마지막 12초에는 시계를 바꾸지 않습니다. 박자가 흔들리면 더 손해입니다.
  ClockFix? _frozen;

  Timer? _timer;
  bool _started = false;
  final Set<int> _resynced = {};

  static const _freezeUs = 12000000;
  static const _openForUs = 2600000;

  /// 되풀이되는 시계는 이만큼 뒤에 다음 차례로 넘어갑니다.
  static const _repeatAfterUs = 7000000;

  /// 오픈 몇 초 전에 시계를 다시 맞출지.
  static const _resyncMarks = [600, 300, 120, 45];

  ClockFix get clock => _frozen ?? state.clock;

  int get openAtUs => clock.monotonicAt(_openUs);

  int get beatAtUs => openAtUs + _golden.beatUs;

  @override
  int leftUs(int monoUs) => openAtUs - monoUs;

  @override
  int beatLeftUs(int monoUs) => beatAtUs - monoUs;

  @override
  int clockUs(int monoUs) => clock.timeAt(monoUs);

  LivePhase phaseAt(int monoUs) {
    final left = beatLeftUs(monoUs);
    if (left > 60000000) return LivePhase.far;
    if (left > 10000000) return LivePhase.near;
    if (left > 0) return LivePhase.count;
    if (left > -_openForUs) return LivePhase.open;
    return LivePhase.after;
  }

  LivePhase get phase => phaseAt(services.clock.nowUs());

  void start() {
    if (_started) return;
    _started = true;
    if (state.basis != _ticket.basis) state.basis = _ticket.basis;
    _aim();
    state.addListener(_changed);
    services.store.addListener(_settingsChanged);
    services.keepAwake(true);
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) => _tick());
    _apply();
    if (!rehearsal) {
      unawaited(state.sync());
      services.telemetry.liveStarted(_ticket.source);
    }
  }

  /// 다음에 열리는 순간을 겨눕니다.
  void _aim() {
    final now = state.nowUs();
    if (rehearsal) {
      _openUs = now + 13000000;
      return;
    }
    final opening = _ticket.opening;
    // 막 열린 순간에 들어와도 지나간 것으로 보지 않도록 조금 앞에서부터 찾습니다.
    _openUs = opening.nextUs(now - (opening.repeats ? 0 : 1000000)) ??
        opening.nextUs(0) ??
        now;
  }

  void _changed() {
    if (_frozen == null) _apply();
    notifyListeners();
  }

  void _settingsChanged() {
    final fresh = services.store.ticket(_ticket.id);
    if (fresh != null && !rehearsal) _adopt(fresh);
    _apply();
    notifyListeners();
  }

  /// 티켓을 고칩니다. 저장해 둔 티켓이면 저장까지 합니다.
  void edit(Ticket next) {
    if (!rehearsal && services.store.ticket(next.id) != null) {
      final same = next.id == _ticket.id;
      services.store.saveTicket(next);
      if (same) return;
    }
    _adopt(next);
    _apply();
    notifyListeners();
  }

  void _adopt(Ticket next) {
    final moved = next.opening != _ticket.opening;
    final elsewhere = next.source != _ticket.source;
    _ticket = next;
    if (elsewhere) {
      _state.removeListener(_changed);
      _state = services.clocks.stateOf(next.source)..addListener(_changed);
      unawaited(_state.sync());
    }
    if (state.basis != next.basis) state.basis = next.basis;
    if (moved || elsewhere) _retarget();
  }

  void _retarget() {
    _frozen = null;
    _resynced.clear();
    _aim();
  }

  /// 지금까지 알게 된 것을 신호와 작은 창에 반영합니다.
  void _apply() {
    _golden = services.goldenFor(_ticket);
    final settings = services.store.settings;
    if (beatLeftUs(services.clock.nowUs()) > -1000000) {
      services.cues.arm(beatAtUs, settings);
    }
    services.pip.update(scene);
    services.pip.setAutoEnter(settings.autoPip && phase != LivePhase.after, scene);
  }

  void _tick() {
    final now = services.clock.nowUs();
    final left = beatLeftUs(now);
    if (_frozen == null && left < _freezeUs && left > 0) {
      _frozen = state.clock;
      _apply();
    }
    final repeats = _ticket.opening.repeats && !rehearsal;
    if (repeats && left < -_repeatAfterUs) {
      _retarget();
      _apply();
      notifyListeners();
      return;
    }
    if (!rehearsal) _resync(left ~/ 1000000);
    final current = phaseAt(now);
    if (current != _lastPhase) {
      _lastPhase = current;
      if (current == LivePhase.after) {
        services.pip.setAutoEnter(false, scene);
      }
      notifyListeners();
    }
  }

  LivePhase? _lastPhase;

  void _resync(int leftSeconds) {
    for (final mark in _resyncMarks) {
      if (leftSeconds > mark || leftSeconds <= mark - 20) continue;
      if (!_resynced.add(mark)) return;
      final age = state.result?.clock.ageAt(services.clock.nowUs());
      if (age != null && age < const Duration(seconds: 70)) return;
      // 신호가 울리기 시작하기 전에 반드시 끝냅니다.
      unawaited(state.sync(
        force: true,
        plan: SamplingPlan.refresh(deadlineUs: beatAtUs - 14000000),
      ));
      return;
    }
  }

  /// 사용자가 직접 다시 맞춥니다.
  Future<void> resync() async {
    if (beatLeftUs(services.clock.nowUs()) < 20000000 &&
        phase != LivePhase.after) {
      return;
    }
    await services.clocks.standard(force: true);
    await state.sync(force: true);
  }

  PipScene get scene => PipScene(
        title: _ticket.displayTitle,
        openAtUs: openAtUs,
        beatAtUs: beatAtUs,
        clockOffsetUs: clock.offsetUs,
        golden: _golden.beatUs != 0,
      );

  /// 지평선의 밝기. 한 시간 전에는 어스름, 직전에는 환합니다.
  double energyAt(int monoUs) {
    final left = beatLeftUs(monoUs) / 1e6;
    if (left <= 0) return 1;
    // 3600초 → 0, 1초 → 1로 이어지는 로그 눈금.
    final t = 1 - math.log(left + 1) / math.log(3600);
    return .10 + .84 * t.clamp(0.0, 1.0);
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_started) {
      state.removeListener(_changed);
      services.store.removeListener(_settingsChanged);
      services.cues.disarm();
      services.pip.setAutoEnter(false, null);
      services.keepAwake(false);
      if (services.pip.active.value) unawaited(services.pip.exit());
    }
    super.dispose();
  }
}
