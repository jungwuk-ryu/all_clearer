import 'dart:async';

import 'package:flutter/foundation.dart';

import 'boundary_estimator.dart';
import 'boundary_sampler.dart';
import 'clock_fix.dart';
import 'monotonic_clock.dart';
import 'sync_backend.dart';
import 'sync_types.dart';
import 'time_source.dart';

enum SyncPhase { idle, measuring, ready }

/// 시계 하나의 현재 상태. 화면은 이 객체를 구독합니다.
class ClockState extends ChangeNotifier {
  ClockState._(this.source, this._service);

  final TimeSource source;
  final ClockService _service;

  SyncPhase _phase = SyncPhase.idle;
  SyncPhase get phase => _phase;
  bool get isMeasuring => _phase == SyncPhase.measuring;

  SyncResult? _result;

  /// 재는 중인 것을 여기서 그만둔다면 내릴 판정. 먼저 재어 둔 것이 있으면 필요 없으므로
  /// 비워 둡니다.
  SyncResult? _draft;
  bool _usesDraft = false;

  /// [result]가 아직 재는 중인 것인지.
  bool get isDraft => _usesDraft && _draft != null;

  SyncResult? get result => isDraft ? _draft : _result;

  SyncProgress? _progress;

  /// 측정 중일 때의 중간 상황.
  SyncProgress? get progress => _progress;

  /// 마지막으로 재기를 마친 단조 시각. 실패한 것도 칩니다.
  int? _triedAtUs;
  int? get triedAtUs => _triedAtUs;

  /// 자동 판정 대신 [basis]로 고정해서 본 결과. 같은 예매처라도 티켓마다 고정한
  /// 시계가 다를 수 있으므로 여기에 담아 두지 않고 물을 때마다 받습니다.
  SyncResult? resultFor(ClockBasis basis) => result?.pinnedTo(basis);

  /// 지금 쓸 수 있는 가장 좋은 시계. 아직 재지 못했으면 표준시, 그것도 없으면 기기
  /// 시계입니다.
  ///
  /// 기기 시계는 찍어 두지 않고 그때그때 읽습니다. 세는 동안 자동 시간 설정이 고쳐 놓을
  /// 수 있습니다.
  ClockFix clockFor(ClockBasis basis) {
    if (source is DeviceSource) return _service.deviceClock();
    final result = resultFor(basis);
    return result == null || result.verdict == ClockVerdict.deviceOnly
        ? _service.bestGuess()
        : result.clock;
  }

  ClockFix get clock => clockFor(ClockBasis.auto);

  /// [clockFor]가 누구의 시계인지. 화면이 "서버 시각"이라고 적어도 되는지 여기서
  /// 정합니다.
  ClockOwner ownerFor(ClockBasis basis) {
    if (source is DeviceSource) return ClockOwner.device;
    final result = this.result;
    if (result == null || result.verdict == ClockVerdict.deviceOnly) {
      return _service._trusted == null
          ? ClockOwner.device
          : ClockOwner.standard;
    }
    if (basis == ClockBasis.server && result.serverClock != null) {
      return ClockOwner.server;
    }
    if (basis == ClockBasis.standard && result.standard != null) {
      return ClockOwner.standard;
    }
    return switch (result.verdict) {
      ClockVerdict.matched ||
      ClockVerdict.skewed ||
      ClockVerdict.unverified =>
        ClockOwner.server,
      _ => ClockOwner.standard,
    };
  }

  /// 이 시계는 아직 재지 않아서 표준시로 대신하고 있는지.
  bool get borrowsStandard => result == null && _service._trusted != null;

  Future<SyncResult> sync({
    SamplingPlan plan = const SamplingPlan(),
    bool force = false,
  }) =>
      _service.sync(source, plan: plan, force: force);

  /// 더 기다릴 수 없을 때, 재던 것을 지금까지의 결과로 마무리합니다. 누가 시작했는지는
  /// 상관없습니다.
  void settle() => _service._running[source.key]?.settle();

  /// 다 잴 때까지 기다리지 않고 지금까지 읽은 것부터 씁니다. 재는 일은 이어 갑니다.
  void useDraft() {
    if (_usesDraft || !isMeasuring) return;
    _usesDraft = true;
    if (isDraft) notifyListeners();
  }

  void _begin() {
    _phase = SyncPhase.measuring;
    _progress = _draft = null;
    _usesDraft = false;
    notifyListeners();
  }

  void _report(SyncProgress progress, {SyncResult? draft}) {
    _progress = progress;
    _draft = draft;
    notifyListeners();
  }

  void _finish(SyncResult result) {
    _phase = SyncPhase.ready;
    _progress = _draft = null;
    _usesDraft = false;
    _result = result;
    _triedAtUs = _service.clock.nowUs();
    notifyListeners();
  }

  void _forget() {
    if (_result == null && _draft == null) return;
    _result = _draft = null;
    _triedAtUs = null;
    notifyListeners();
  }
}

/// 지금 재고 있는 일 하나.
class _Run {
  final Completer<SyncResult> _done = Completer();
  Future<SyncResult> get result => _done.future;

  Completer<void> _enough = Completer();
  Future<void> get enough => _enough.future;
  bool get isSettled => _enough.isCompleted;

  void settle() {
    if (!isSettled) _enough.complete();
  }

  /// 잠들었다 깨어나 처음부터 다시 잽니다. 그만두라던 말도 옛일입니다.
  void renew() {
    settle();
    _enough = Completer();
  }
}

/// 여러 시계를 측정하고 결과를 보관합니다.
///
/// 같은 사이트를 여러 화면에서 보더라도 측정은 한 번만 하고, 측정 중에 다시
/// 요청하면 진행 중인 측정을 함께 기다립니다.
class ClockService {
  ClockService({
    SyncBackend? backend,
    MonotonicClock? clock,
    this._wallUs = _deviceWallUs,
  })  : _backend = backend ?? SyncBackend(),
        clock = clock ?? MonotonicClock.instance;

  final SyncBackend _backend;
  final MonotonicClock clock;

  /// 기기 설정에 보이는 시각(epoch µs).
  final int Function() _wallUs;

  static int _deviceWallUs() => DateTime.now().microsecondsSinceEpoch;

  final Map<String, ClockState> _states = {};
  final Map<String, _Run> _running = {};

  StandardMeasurement? _standard;
  Future<StandardMeasurement?>? _standardRunning;

  /// 벽시계와 단조 시계가 벌어진 정도. 잠들면 멈추는 시계에서만 살핍니다.
  int? _gapUs;

  /// 잠들었다 깨어나 재어 둔 것을 버린 횟수.
  int get nights => _nights;
  int _nights = 0;

  /// 표준시 측정값을 다시 쓰는 시간. 발진기 흐름으로 6ms 정도 늘어나는 동안입니다.
  static const standardLifetime = Duration(minutes: 5);

  /// 사이트 측정값을 그대로 보여줘도 되는 시간.
  static const freshFor = Duration(minutes: 3);

  /// 서버가 대답하지 않았을 때 다시 물어보기까지 기다리는 시간.
  static const retryAfter = Duration(seconds: 20);

  /// 벽시계가 단조 시계보다 이만큼 더 가 있으면 그사이 단조 시계가 멈췄다고 봅니다.
  static const _asleep = Duration(milliseconds: 300);

  /// 다시 재지 못했을 때 먼저 재어 둔 서버 시계를 이어서 쓰는 시간. 발진기 흐름으로
  /// 72ms까지 늘어날 수 있지만, 어긋난 서버를 표준시로 세는 것보다 훨씬 낫습니다.
  static const keepFor = Duration(hours: 1);

  static const _deviceErrorUs = 500000;

  ClockState stateOf(TimeSource source) =>
      _states.putIfAbsent(source.key, () => ClockState._(source, this));

  /// 기기의 벽시계를 단조 시계 위에 옮긴 것. 오차는 알 수 없습니다.
  ClockFix deviceClock() {
    final before = clock.nowUs();
    return ClockFix(
      offsetUs: _wallUs() - before,
      errorUs: _deviceErrorUs,
      measuredAtUs: before,
    );
  }

  /// 아직 믿을 만한 표준시. 연결이 끊긴 채로 몇 시간이 지나 기기 시계보다 못해졌으면
  /// 없는 것으로 칩니다.
  StandardMeasurement? get _trusted {
    final standard = _standard;
    if (standard == null) return null;
    return standard.clock.errorAt(clock.nowUs()) > _deviceErrorUs
        ? null
        : standard;
  }

  /// 재 둔 표준시, 없으면 기기 시계.
  ClockFix bestGuess() => _trusted?.clock ?? deviceClock();

  /// 표준시로 본 지금(epoch µs). 아직 구하지 못했으면 기기 시계를 씁니다.
  int standardNowUs() => bestGuess().timeAt(clock.nowUs());

  /// 기기가 잠든 사이 단조 시계가 멈췄는지 살피고, 그랬다면 재어 둔 것을 모두
  /// 버립니다.
  ///
  /// 웹 브라우저의 시계(`performance.now()`)는 휴대폰이나 노트북이 잠들면 함께
  /// 멈춥니다. 그 위에 얹어 둔 시각은 잠든 만큼 늦어지므로, 다시 잴 때까지는 기기
  /// 시계로 셉니다.
  void dropIfSlept() {
    if (clock.survivesSleep) return;
    final gap = _wallUs() - clock.nowUs();
    final before = _gapUs;
    _gapUs = gap;
    // 벽시계가 뒤로 간 것은 잠든 것이 아니라 누가 시계를 고친 것입니다.
    if (before == null || gap - before < _asleep.inMicroseconds) return;
    _nights++;
    _standard = null;
    for (final state in _states.values) {
      state._forget();
    }
    // 재던 것도 앞뒤가 맞지 않습니다. 끊긴 연결을 기다리지 말고 바로 다시 잽니다.
    for (final run in _running.values) {
      run.settle();
    }
  }

  Future<StandardMeasurement?> standard({bool force = false}) {
    dropIfSlept();
    final cached = _standard;
    if (!force &&
        cached != null &&
        cached.clock.ageAt(clock.nowUs()) < standardLifetime) {
      return Future.value(cached);
    }
    return _standardRunning ??= () async {
      try {
        while (true) {
          final nights = _nights;
          final fresh = await _backend.measureStandard();
          dropIfSlept();
          // 재는 사이에 잠들었다 깨어났으면 앞뒤가 맞지 않습니다.
          if (nights != _nights) continue;
          if (fresh != null && _improves(fresh.clock)) _standard = fresh;
          return _trusted;
        }
      } catch (error, stack) {
        if (error is! SyncException) {
          Zone.current.handleUncaughtError(error, stack);
        }
        return _trusted;
      } finally {
        _standardRunning = null;
      }
    }();
  }

  /// 새로 구한 표준시로 바꿀 만한지. UDP가 잠깐 막혀 ±350ms로밖에 못 구했다고 몇 분
  /// 전에 ±3ms로 구해 둔 것을 버리지 않습니다. 둘이 어긋나면 지금 것을 믿습니다.
  bool _improves(ClockFix fresh) {
    final old = _trusted?.clock;
    if (old == null) return true;
    final worn = old.errorAt(clock.nowUs());
    return fresh.errorUs <= worn * 3 ||
        (fresh.offsetUs - old.offsetUs).abs() > fresh.errorUs + worn;
  }

  Future<SyncResult> sync(
    TimeSource source, {
    SamplingPlan plan = const SamplingPlan(),
    bool force = false,
  }) {
    dropIfSlept();
    final state = stateOf(source);
    final existing = state._result;
    if (!force && existing != null && _isFresh(state, existing)) {
      return Future.value(existing);
    }
    if (_running[source.key] case final run?) return run.result;
    final run = _running[source.key] = _Run();
    _measure(state, plan, run).whenComplete(() {
      _running.remove(source.key);
    }).then(run._done.complete, onError: run._done.completeError);
    return run.result;
  }

  /// 다시 재지 않아도 되는지. 연결이 끊겨 아무것도 구하지 못했던 것은 언제든 바로
  /// 다시 잽니다.
  bool _isFresh(ClockState state, SyncResult result) {
    if (result.verdict == ClockVerdict.deviceOnly) return false;
    final (since, lifetime) = switch (result.failure) {
      null => (result.measuredAtUs, freshFor),
      // 시각을 알려 주지 않는 서버는 다시 물어도 마찬가지입니다.
      SyncFailure.noDate || SyncFailure.staleDate => (state._triedAtUs!, freshFor),
      _ => (state._triedAtUs!, retryAfter),
    };
    return clock.nowUs() - since < lifetime.inMicroseconds;
  }

  Future<SyncResult> _measure(
      ClockState state, SamplingPlan plan, _Run run) async {
    while (true) {
      state._begin();
      final nights = _nights;
      final result = switch (state.source) {
        final SiteSource site => await _measureSite(site, plan, state, run),
        final StandardSource source =>
          _standardResult(source, await _standardFor(run)),
        final DeviceSource source => _deviceResult(source),
      };
      dropIfSlept();
      if (nights != _nights) {
        run.renew();
        continue;
      }
      state._finish(result);
      return result;
    }
  }

  /// 표준시를 구하되, 더 기다릴 수 없게 되면 있는 것으로 대신합니다.
  Future<StandardMeasurement?> _standardFor(_Run run) =>
      Future.any([standard(), run.enough.then((_) => _trusted)]);

  Future<SyncResult> _measureSite(
    SiteSource site,
    SamplingPlan plan,
    ClockState state,
    _Run run,
  ) async {
    final reference = await _standardFor(run);
    final before = _stillGood(state);
    SyncResult keep(SyncFailure reason) => before == null
        ? _standardResult(site, reference, failure: reason)
        : judgeClock(site, before, reference, failure: reason);
    if (run.isSettled) return keep(SyncFailure.timeout);
    SiteMeasurement? soFar;
    var isOver = false;
    try {
      final measurement = await Future.any([
        run.enough.then((_) =>
            soFar ?? (throw const SyncException(SyncFailure.timeout))),
        _backend.measureSite(
          site,
          plan: reference == null
              ? plan
              : plan.copyWith(
                  // 표준시와 맞는지만 확인하면 되므로 조금 덜 조여도 충분합니다.
                  targetUs: 16000,
                  guesses: _guesses(state.result, reference.clock),
                ),
          onProgress: (p) {
            // 그만둔 뒤에 뒤늦게 오는 소식은 다음에 재는 것과 섞지 않습니다.
            if (isOver || run.isSettled) return;
            soFar = p.soFar;
            state._report(p, draft: switch (p.soFar) {
              final read? when before == null => read.middle.isSharp
                  ? judgeClock(site, read, reference)
                  : state._draft,
              _ => null,
            });
          },
          enough: run.enough,
        ),
      ]);
      return before != null && _isBlurred(measurement, before)
          ? keep(SyncFailure.timeout)
          : judgeClock(site, measurement, reference);
    } on SyncException catch (e) {
      return keep(e.reason);
    } catch (error, stack) {
      // 있어서는 안 되는 오류입니다. 알리기는 하되 시계는 계속 갑니다.
      Zone.current.handleUncaughtError(error, stack);
      return keep(SyncFailure.other);
    } finally {
      isOver = true;
    }
  }

  /// 서버 시계가 있을 법한 자리. 첫 번째는 늘 표준시입니다.
  ///
  /// 어긋난 것을 이미 확인한 서버라면 그 자리부터 찔러 봅니다. 요청도 덜 들고, 오픈이
  /// 코앞일 때 더 빨리 끝납니다.
  List<ClockGuess> _guesses(SyncResult? last, ClockFix standard) {
    final now = clock.nowUs();
    final server =
        last?.verdict == ClockVerdict.skewed ? last!.serverClock : null;
    return [
      ClockGuess(
        offsetUs: standard.offsetUs,
        errorUs: standard.errorAt(now),
        weight: server == null ? .7 : .25,
      ),
      if (server != null)
        ClockGuess(
          offsetUs: server.offsetUs,
          errorUs: server.errorAt(now),
          weight: .6,
        ),
    ];
  }

  /// 재지 못했을 때 이어서 쓸 수 있는, 먼저 재어 둔 것.
  SiteMeasurement? _stillGood(ClockState state) {
    final site = state.result?.site;
    return site != null &&
            clock.nowUs() - site.measuredAtUs < keepFor.inMicroseconds
        ? site
        : null;
  }

  /// 새로 잰 것이 먼저 잰 것을 밀어낼 만큼 또렷하지 못한지.
  ///
  /// 오픈이 다가오면 몰려든 사람들 때문에 서버가 대답을 몇 번 하다 말거나 몇 초씩
  /// 끕니다. 그때 겨우 읽은 값으로, 한가할 때 또렷하게 재 둔 시계를 바꾸지 않습니다.
  /// 또렷한데도 서로 어긋나면 그사이 서버의 시계가 바뀐 것이므로 새것을 믿습니다.
  bool _isBlurred(SiteMeasurement fresh, SiteMeasurement before) {
    final now = fresh.middle;
    final then = before.middle;
    if (!now.isSharp && then.isSharp) return true;
    final worn = then.maxErrorUs +
        driftOver(fresh.measuredAtUs - before.measuredAtUs);
    return now.maxErrorUs > worn * 3 &&
        (now.offsetUs - then.offsetUs).abs() <= now.maxErrorUs + worn;
  }

  SyncResult _standardResult(
    TimeSource source,
    StandardMeasurement? reference, {
    SyncFailure? failure,
  }) {
    if (reference == null) return _deviceResult(source, failure: failure);
    return SyncResult(
      source: source,
      verdict: ClockVerdict.standardOnly,
      clock: reference.clock,
      standard: reference,
      failure: failure,
    );
  }

  SyncResult _deviceResult(TimeSource source, {SyncFailure? failure}) =>
      SyncResult(
        source: source,
        verdict: ClockVerdict.deviceOnly,
        clock: deviceClock(),
        failure: failure ??
            (source is DeviceSource ? null : SyncFailure.offline),
      );
}
