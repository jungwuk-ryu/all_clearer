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
  SyncResult? get result => _result;

  SyncProgress? _progress;

  /// 측정 중일 때의 중간 상황.
  SyncProgress? get progress => _progress;

  ClockBasis _basis = ClockBasis.auto;
  ClockBasis get basis => _basis;

  /// 자동 판정 대신 특정 시계를 고정합니다.
  set basis(ClockBasis value) {
    if (_basis == value) return;
    _basis = value;
    notifyListeners();
  }

  /// [basis]를 반영한 결과.
  SyncResult? get effective => _result?.pinnedTo(_basis);

  /// 지금 쓸 수 있는 가장 좋은 시계. 아직 재지 못했으면 표준시, 그것도 없으면 기기
  /// 시계입니다.
  ///
  /// 기기 시계는 찍어 두지 않고 그때그때 읽습니다. 세는 동안 자동 시간 설정이 고쳐 놓을
  /// 수 있습니다.
  ClockFix get clock {
    if (source is DeviceSource) return _service.deviceClock();
    final result = effective;
    return result == null || result.verdict == ClockVerdict.deviceOnly
        ? _service.bestGuess()
        : result.clock;
  }

  /// [clock]이 누구의 시계인지. 화면이 "서버 시각"이라고 적어도 되는지 여기서 정합니다.
  ClockOwner get owner {
    if (source is DeviceSource) return ClockOwner.device;
    final result = effective;
    if (result == null || result.verdict == ClockVerdict.deviceOnly) {
      return _service._standard == null
          ? ClockOwner.device
          : ClockOwner.standard;
    }
    if (_basis == ClockBasis.server && result.serverClock != null) {
      return ClockOwner.server;
    }
    if (_basis == ClockBasis.standard && result.standard != null) {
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
  bool get borrowsStandard => effective == null && _service._standard != null;

  /// 지금 이 시계가 가리키는 시각(epoch µs).
  int nowUs() => clock.timeAt(_service.clock.nowUs());

  Future<SyncResult> sync({
    SamplingPlan plan = const SamplingPlan(),
    bool force = false,
  }) =>
      _service.sync(source, plan: plan, force: force);

  void _update(SyncPhase phase, {SyncResult? result, SyncProgress? progress}) {
    _phase = phase;
    _result = result ?? _result;
    _progress = progress;
    notifyListeners();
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
  final Map<String, Future<SyncResult>> _running = {};

  StandardMeasurement? _standard;
  Future<StandardMeasurement?>? _standardRunning;

  /// 표준시 측정값을 다시 쓰는 시간. 발진기 흐름으로 6ms 정도 늘어나는 동안입니다.
  static const standardLifetime = Duration(minutes: 5);

  /// 사이트 측정값을 그대로 보여줘도 되는 시간.
  static const freshFor = Duration(minutes: 3);

  ClockState stateOf(TimeSource source) =>
      _states.putIfAbsent(source.key, () => ClockState._(source, this));

  /// 기기의 벽시계를 단조 시계 위에 옮긴 것. 오차는 알 수 없습니다.
  ClockFix deviceClock() {
    final before = clock.nowUs();
    return ClockFix(
      offsetUs: _wallUs() - before,
      errorUs: 500000,
      measuredAtUs: before,
    );
  }

  /// 재 둔 표준시, 없으면 기기 시계.
  ClockFix bestGuess() => _standard?.clock ?? deviceClock();

  /// 표준시로 본 지금(epoch µs). 아직 구하지 못했으면 기기 시계를 씁니다.
  int standardNowUs() => bestGuess().timeAt(clock.nowUs());

  Future<StandardMeasurement?> standard({bool force = false}) {
    final cached = _standard;
    if (!force &&
        cached != null &&
        cached.clock.ageAt(clock.nowUs()) < standardLifetime) {
      return Future.value(cached);
    }
    return _standardRunning ??= () async {
      try {
        final fresh = await _backend.measureStandard();
        if (fresh != null) _standard = fresh;
        return fresh ?? _standard;
      } catch (error, stack) {
        if (error is! SyncException) {
          Zone.current.handleUncaughtError(error, stack);
        }
        return _standard;
      } finally {
        _standardRunning = null;
      }
    }();
  }

  Future<SyncResult> sync(
    TimeSource source, {
    SamplingPlan plan = const SamplingPlan(),
    bool force = false,
  }) {
    final state = stateOf(source);
    final existing = state.result;
    if (!force &&
        existing != null &&
        existing.verdict != ClockVerdict.deviceOnly &&
        existing.clock.ageAt(clock.nowUs()) < freshFor) {
      return Future.value(existing);
    }
    // 콜백 안에서 완료된 뒤 지워지도록 블록 본문으로 둡니다.
    return _running[source.key] ??= _measure(state, plan).whenComplete(() {
      _running.remove(source.key);
    });
  }

  Future<SyncResult> _measure(ClockState state, SamplingPlan plan) async {
    state._update(SyncPhase.measuring);
    final result = switch (state.source) {
      final SiteSource site => await _measureSite(site, plan, state),
      final StandardSource source => _standardResult(source, await standard()),
      final DeviceSource source => _deviceResult(source),
    };
    state._update(SyncPhase.ready, result: result);
    return result;
  }

  Future<SyncResult> _measureSite(
    SiteSource site,
    SamplingPlan plan,
    ClockState state,
  ) async {
    final reference = await standard();
    try {
      final measurement = await _backend.measureSite(
        site,
        plan: reference == null
            ? plan
            : plan.copyWith(
                // 표준시와 맞는지만 확인하면 되므로 조금 덜 조여도 충분합니다.
                targetUs: 16000,
                guesses: [
                  ClockGuess(
                    offsetUs: reference.clock.offsetUs,
                    errorUs: reference.clock.errorAt(clock.nowUs()),
                  ),
                ],
              ),
        onProgress: (p) => state._update(SyncPhase.measuring, progress: p),
      );
      return judgeClock(site, measurement, reference);
    } on SyncException catch (e) {
      return _standardResult(site, reference, failure: e.reason);
    } catch (error, stack) {
      // 있어서는 안 되는 오류입니다. 알리기는 하되 시계는 표준시로 계속 갑니다.
      Zone.current.handleUncaughtError(error, stack);
      return _standardResult(site, reference, failure: SyncFailure.other);
    }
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
