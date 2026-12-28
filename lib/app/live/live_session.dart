import 'dart:async';

import 'package:flutter/widgets.dart';

import '../core/cue/cue_plan.dart';
import '../core/time/boundary_sampler.dart';
import '../core/time/clock_fix.dart';
import '../core/time/clock_service.dart';
import '../core/time/sync_types.dart';
import '../core/timing/countdown.dart';
import '../core/timing/golden_timing.dart';
import '../data/ticket.dart';
import '../platform/pip_output.dart';
import '../services/services.dart';
import '../services/spotlight.dart';

enum LivePhase {
  /// 1분 넘게 남음.
  far,

  /// 1분 안쪽.
  near,

  /// 마지막 10초와 그 조금 전. 숫자와 해만 남기고 박자를 탑니다.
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
class LiveSession extends ChangeNotifier implements Countdown, Performer {
  LiveSession(
    this.services,
    this._ticket, {
    this.rehearsal = false,
    this.embedded = false,
  }) : _state = services.clocks.stateOf(_ticket.source);

  final AppServices services;

  ClockState _state;
  ClockState get state => _state;

  /// 이 티켓에 고정한 기준까지 반영한 측정 결과.
  SyncResult? get result => state.resultFor(_ticket.basis);

  /// 지금 누구의 시계로 세고 있는지.
  ClockOwner get owner => state.ownerFor(_ticket.basis);

  /// 오픈을 미리 겪어 보는 연습. 13초 뒤에 열리는 것으로 칩니다.
  final bool rehearsal;

  /// 넓은 화면의 한 칸에 저절로 펼쳐진 것. 사용자가 일부러 연 것이 아니므로, 오픈이
  /// 멀었으면 서버에 요청을 보내거나 화면을 켜 두지 않습니다.
  final bool embedded;

  Ticket _ticket;
  Ticket get ticket => _ticket;

  late int _openUs;

  /// 서버 시계로 오픈하는 순간(epoch µs).
  int get openUs => _openUs;

  GoldenTiming _golden = const GoldenTiming.plain();
  GoldenTiming get golden => _golden;

  /// 마지막 12초에는 시계를 바꾸지 않습니다. 박자가 흔들리면 더 손해입니다.
  ///
  /// 다만 어림으로 세던 중에 제대로 잰 시계를 처음 얻으면 그때는 바꿉니다. 몇 초씩
  /// 틀린 폰의 시계로 끝까지 고른 박자를 타 봐야 소용이 없습니다.
  ClockFix? _frozen;
  int _frozenInsight = 0;

  /// 마지막으로 살폈을 때까지 기기가 잠들었던 횟수.
  int _nights = 0;

  Timer? _timer;
  Timer? _alarm;
  AppLifecycleListener? _lifecycle;
  bool _started = false;
  bool _awake = false;
  final Set<int> _resynced = {};

  static const _freezeUs = 12000000;

  /// 숫자는 해가 튈 자리를 내주느라 12초부터 움직입니다. 다른 것은 그 전에 비켜야
  /// 겹치지 않습니다.
  static const _countUs = 12500000;
  static const _hourUs = 3600000000;

  /// 재는 일은 신호가 울리기 시작하기 전에 끝냅니다.
  static const _settleUs = 14000000;

  /// 처음 재는 서버라면 그때까지 읽은 것으로 세기 시작하되, 여기까지는 마저 잽니다.
  /// 덜 읽은 시계로 끝까지 고르게 세는 것보다, 도중에 한 번 바로잡는 쪽이 낫습니다.
  static const _lastCallUs = 6000000;

  /// 재기 시작해서 쓸 만한 것을 얻는 데 드는 시간. 이만큼도 남지 않았으면 재지
  /// 않습니다.
  static const _worthUs = 3000000;
  static const _openForUs = 2600000;

  /// 오픈 몇 초 전에 시계를 다시 맞출지.
  static const _resyncMarks = [600, 300, 120, 45];

  ClockFix get clock => _frozen ?? state.clockFor(_ticket.basis);

  /// 시계를 얼마나 아는지. 기기 시계뿐이면 0, 표준시로 어림하면 1, 서버를 재는 중이면
  /// 2, 다 쟀으면 3.
  int get _insight {
    final result = state.result;
    if (result == null || result.verdict == ClockVerdict.deviceOnly) {
      return owner == ClockOwner.device ? 0 : 1;
    }
    if (state.isDraft) return 2;
    return switch (result.failure) {
      // 서버가 대답하지 않아 표준시로 대신하고 있습니다. 먼저 재어 둔 것이 있거나,
      // 시각을 알려 주지 않는 서버라면 더 알 것이 없습니다.
      SyncFailure.timeout || SyncFailure.offline || SyncFailure.other
          when result.site == null =>
        1,
      _ => 3,
    };
  }

  /// 오픈을 얼마나 앞두고 재는 일을 끝내야 하는지.
  int get _untilUs => _insight < 3 ? _lastCallUs : _settleUs;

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
    if (left > _countUs) return LivePhase.near;
    if (left > 0) return LivePhase.count;
    if (left > -_openForUs) return LivePhase.open;
    return LivePhase.after;
  }

  LivePhase get phase => phaseAt(services.clock.nowUs());

  /// 이 카운트다운을 보여주는 화면의 수.
  ///
  /// 목록 옆 칸에 있던 것을 크게 키우면 둘이 됩니다. 그 상태로 창이 좁아지면(작은 창,
  /// 화면 분할, 접기, 돌리기) 칸이 먼저 사라지므로, 마지막 화면이 놓을 때 끝냅니다.
  int _screens = 0;

  void hold() => _screens++;

  void release() {
    if (--_screens == 0) dispose();
  }

  void start() {
    if (_started) return;
    _started = true;
    _nights = services.clocks.nights;
    _aim();
    state.addListener(_changed);
    services.store.addListener(_settingsChanged);
    services.spotlight.take(this, behind: embedded);
    _lifecycle = AppLifecycleListener(onResume: _resumed);
    _timer = Timer.periodic(_tickEvery, (_) => _tick());
    _keepAwake();
    _apply();
    // 화면을 짓는 도중에 불리므로, 다른 화면까지 알리는 일은 다 지은 뒤에 합니다.
    scheduleMicrotask(() {
      if (_disposed || rehearsal) return;
      _syncIfUseful();
      if (!embedded) services.telemetry.liveStarted(_ticket.source);
    });
  }

  /// 다른 앱에 다녀온 사이 시계가 흘렀을 수 있습니다. 재어 둔 지 얼마 안 됐으면 그대로
  /// 씁니다.
  void _resumed() {
    if (rehearsal || _frozen != null) return;
    _syncIfUseful();
    _apply();
  }

  /// 사용자가 일부러 열어 본 것인지.
  bool get _deliberate => !embedded || _expanded;

  void _syncIfUseful() {
    final left = beatLeftUs(services.clock.nowUs());
    if (!_deliberate && left > 24 * _hourUs) return;
    // 마지막 순간에는 새로 재지 않습니다.
    if (left > 0 && left < _untilUs + _worthUs) return;
    unawaited(state.sync());
  }

  void _keepAwake() {
    // 매시나 매분 열리는 시계는 늘 곧 열립니다. 목록 옆에 저절로 펼쳐진 채로 화면을
    // 밤새 켜 두지 않습니다.
    final on = _deliberate ||
        _ticket.opening.remindable &&
            beatLeftUs(services.clock.nowUs()).abs() < _hourUs;
    if (on == _awake) return;
    _awake = on;
    services.keepAwake(on);
  }

  @override
  void onSpotlight() {
    services.keepAwake(_awake);
    _apply();
  }

  /// 다음에 열리는 순간을 겨눕니다.
  void _aim() {
    _resynced.clear();
    final now = clockUs(services.clock.nowUs());
    if (rehearsal) {
      _openUs = now + 13000000;
      // 연습하는 사이에 진짜 시계가 맞춰지더라도 세던 박자는 그대로 갑니다.
      _frozen = clock;
      return;
    }
    final opening = _ticket.opening;
    // 막 열린 순간에 들어와도 지나간 것으로 보지 않도록 조금 앞에서부터 찾습니다.
    _openUs = opening.nextUs(now - (opening.repeats ? 0 : 1000000)) ??
        opening.nextUs(0) ??
        now;
  }

  void _changed() {
    if (_frozen == null) {
      // 틀린 시계로 골라 둔 차례는, 시계가 바로잡히고 나면 다음 차례가 아닐 수
      // 있습니다.
      final shifted = (clock.offsetUs - _armedOffsetUs).abs() > 100000;
      if (shifted && !rehearsal && leftUs(services.clock.nowUs()) > 0) _aim();
      _apply();
    }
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
    }
    if (moved || elsewhere) _retarget();
    if (elsewhere) _syncIfUseful();
  }

  void _retarget() {
    _frozen = null;
    _aim();
  }

  /// 신호를 예약할 때 쓴 시계.
  int _armedOffsetUs = 0;

  /// 지금까지 알게 된 것을 신호와 작은 창에 반영합니다.
  void _apply() {
    _golden = services.goldenFor(_ticket);
    _armedOffsetUs = clock.offsetUs;
    if (!services.spotlight.has(this)) return;
    final settings = services.store.settings;
    services.cues.arm(beatAtUs, settings);
    services.pip.update(scene);
    _autoPip(settings.autoPip && phase != LivePhase.after);
  }

  /// 안드로이드의 작은 창은 앱 화면 전체를 줄인 것이라, 한 칸에 들어 있을 때는 저절로
  /// 띄우지 않습니다.
  void _autoPip(bool on) => services.pip.setAutoEnter(
      on && !(embedded && !expanded && services.pip.showsApp), scene);

  /// 한 칸에 있다가 전체 화면으로 커진 상태.
  bool _expanded = false;
  bool get expanded => _expanded;
  set expanded(bool value) {
    if (_disposed || _expanded == value) return;
    _expanded = value;
    if (value && !rehearsal) {
      services.telemetry.liveStarted(_ticket.source);
      _syncIfUseful();
    }
    _keepAwake();
    _apply();
  }

  /// 장면이 바뀌는 순간이 다음 똑딱임보다 먼저 오면 그 순간에 딱 맞춰 깨어납니다.
  void _wakeAtBoundary(int left) {
    for (final edge in const [60000000, _countUs, 0, -_openForUs]) {
      final wait = left - edge;
      if (wait < 0 || wait > _tickEvery.inMicroseconds) continue;
      _alarm?.cancel();
      _alarm = Timer(Duration(microseconds: wait + 200), _tick);
      return;
    }
  }

  static const _tickEvery = Duration(milliseconds: 200);

  void _tick() {
    services.clocks.dropIfSlept();
    if (!rehearsal) {
      if (services.clocks.nights != _nights) {
        _nights = services.clocks.nights;
        _frozen = null;
        _syncIfUseful();
      }
      if (_frozen != null && _insight != _frozenInsight) {
        _frozen = null;
        _changed();
      }
      _settle();
    }
    // 기기 시계로 세는 동안에는 그 시계가 언제든 고쳐질 수 있고, 표준시는 다른 곳에서
    // 구해집니다. 이 서버를 잰 결과만 알려 오므로, 나머지는 직접 살펴야 합니다.
    if ((clock.offsetUs - _armedOffsetUs).abs() > 3000) _changed();
    final now = services.clock.nowUs();
    final left = beatLeftUs(now);
    _wakeAtBoundary(left);
    if (_frozen == null && left < _freezeUs && left > 0) {
      _frozenInsight = _insight;
      _frozen = clock;
      _apply();
    }
    final repeats = _ticket.opening.repeats && !rehearsal;
    if (repeats && left < -_ticket.opening.graceUs) {
      _retarget();
      _apply();
      notifyListeners();
      return;
    }
    if (!rehearsal) _resync(left);
    _keepAwake();
    final current = phaseAt(now);
    if (current != _lastPhase) {
      _lastPhase = current;
      if (current == LivePhase.after && services.spotlight.has(this)) {
        _autoPip(false);
      }
      notifyListeners();
    }
  }

  LivePhase? _lastPhase;

  /// 재는 일이 박자를 흔들지 않도록 제때 끝냅니다. 첫 화면이 먼저 시작한 것일 수도 있고,
  /// 붐비는 서버는 몇십 초를 끌기도 합니다.
  ///
  /// 언제 끝낼지 미리 정해 두지 않고 그때그때 봅니다. 재는 사이에 틀린 폰의 시계가
  /// 바로잡히면 남은 시간도 달라집니다.
  void _settle() {
    if (!state.isMeasuring) return;
    final left = beatLeftUs(services.clock.nowUs());
    if (left <= 0 || left >= _settleUs) return;
    if (left < _untilUs) return state.settle();
    state.useDraft();
  }

  void _resync(int leftUs) {
    if (state.isMeasuring || leftUs < _untilUs + _worthUs) return;
    // 뒤로 간 웹 페이지에서는 똑딱임이 1분에 한 번으로 줄기도 합니다. 때를 조금
    // 지나쳤어도 다시 잽니다.
    final mark =
        _resyncMarks.where((m) => leftUs <= m * 1000000).lastOrNull;
    if (mark == null || _resynced.contains(mark)) return;
    if (state.result case final last?) {
      final now = services.clock.nowUs();
      if (last.failure != null) {
        // 방금 실패한 서버를 바로 또 부르지는 않습니다.
        if (now - state.triedAtUs! < 5000000) return;
      } else if (now - last.measuredAtUs < 70000000) {
        _resynced.add(mark);
        return;
      }
    }
    // 오픈이 코앞인데 이 서버를 아직 모르면, 알게 될 때까지 다시 물어봅니다.
    if (_insight == 3 || mark != _resyncMarks.last) _resynced.add(mark);
    unawaited(state.sync(force: true, plan: const SamplingPlan.refresh()));
  }

  /// 지금 다시 맞춰도 되는지. 오픈이 코앞이면 다 재기도 전에 열립니다.
  bool get canResync =>
      phase == LivePhase.after ||
      beatLeftUs(services.clock.nowUs()) >= _untilUs + _worthUs;

  /// 사용자가 직접 다시 맞춥니다.
  Future<void> resync() async {
    if (!canResync) return;
    await services.clocks.standard(force: true);
    await state.sync(force: true);
  }

  PipScene get scene => PipScene(
        title: _ticket.displayTitle,
        openAtUs: openAtUs,
        beatAtUs: beatAtUs,
        clockOffsetUs: clock.offsetUs,
        golden: _golden.beatUs != 0,
        flash: services.store.settings.flash,
      );

  double energyAt(int monoUs) => horizonEnergy(beatLeftUs(monoUs));

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _alarm?.cancel();
    _lifecycle?.dispose();
    if (_started) {
      state.removeListener(_changed);
      services.store.removeListener(_settingsChanged);
      if (services.spotlight.has(this)) {
        services.cues.disarm();
        services.pip.setAutoEnter(false, null);
        services.keepAwake(false);
        if (services.pip.active.value) unawaited(services.pip.exit());
      }
      services.spotlight.leave(this);
    }
    super.dispose();
  }
}
