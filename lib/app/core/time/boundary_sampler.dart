import 'dart:math' as math;

import 'boundary_estimator.dart';
import 'monotonic_clock.dart';

/// 시계를 맞추지 못한 이유.
enum SyncFailure {
  /// 인터넷에 연결되어 있지 않거나 주소를 찾을 수 없음.
  offline,

  /// 서버가 제때 응답하지 않음.
  timeout,

  /// 응답에 `Date` 헤더가 없음.
  noDate,

  /// 캐시된 응답이라 `Date`가 흐르지 않음.
  staleDate,

  /// 그 밖의 오류.
  other,
}

class SyncException implements Exception {
  const SyncException(this.reason, [this.detail]);

  final SyncFailure reason;
  final String? detail;

  @override
  String toString() =>
      'SyncException($reason${detail == null ? '' : ', $detail'})';
}

/// 요청 한 번을 정해진 순간에 보내는 쪽(실제 네트워크 또는 시뮬레이터).
abstract class DateProber {
  /// 다음 요청을 바로 쏠 수 있도록 연결을 준비합니다.
  Future<void> prepare();

  /// 단조 시각 [sendAtUs]에 요청을 보내고 결과를 기록합니다.
  Future<DateProbe> send(int sendAtUs);
}

class SamplingPlan {
  const SamplingPlan({
    this.maxProbes = 14,
    this.maxProbesWhenDoubtful = 20,
    this.targetUs = 7000,
    this.evidenceUs = 30000,
    this.maxFailures = 3,
    this.deadlineUs,
    this.guesses = const [],
  });

  /// 오픈이 가까울 때 다시 맞추는 가벼운 측정.
  const SamplingPlan.refresh({this.deadlineUs, this.guesses = const []})
      : maxProbes = 8,
        maxProbesWhenDoubtful = 10,
        targetUs = 12000,
        evidenceUs = 40000,
        maxFailures = 2;

  final int maxProbes;

  /// 측정값끼리 모순될 때(서버가 여러 대이거나 Date를 캐시할 때) 허용하는 요청 수.
  final int maxProbesWhenDoubtful;

  /// 도착 오프셋의 80% 구간이 이 폭보다 좁아지면 멈춥니다.
  final int targetUs;

  /// 가정 없이 측정값만으로 막은 구간이 이 폭보다 좁아야 멈춥니다.
  final int evidenceUs;
  final int maxFailures;

  /// 이 단조 시각을 넘기면 있는 결과로 마무리합니다.
  final int? deadlineUs;
  final List<ClockGuess> guesses;

  SamplingPlan copyWith({
    int? maxProbes,
    int? targetUs,
    int? evidenceUs,
    List<ClockGuess>? guesses,
  }) =>
      SamplingPlan(
        maxProbes: maxProbes ?? this.maxProbes,
        maxProbesWhenDoubtful: maxProbesWhenDoubtful,
        targetUs: targetUs ?? this.targetUs,
        evidenceUs: evidenceUs ?? this.evidenceUs,
        maxFailures: maxFailures,
        deadlineUs: deadlineUs,
        guesses: guesses ?? this.guesses,
      );
}

/// 측정을 처음부터 끝까지 진행합니다. [enough]가 끝나면 다음 요청을 보내지 않습니다.
Future<BoundaryEstimator> sampleBoundary({
  required MonotonicClock clock,
  required DateProber prober,
  SamplingPlan plan = const SamplingPlan(),
  int? networkRttUs,
  void Function(BoundaryEstimator estimator)? onProgress,
  Future<void>? enough,
}) async {
  final estimator =
      BoundaryEstimator(guesses: plan.guesses, networkRttUs: networkRttUs);
  final deadline = plan.deadlineUs;
  var stopped = false;
  enough?.then((_) => stopped = true);
  var failures = 0;
  SyncException? lastError;

  while (true) {
    final count = estimator.probes.length;
    if (count >= plan.maxProbes) {
      final doubtful = estimator.estimate()!.agreement < .9;
      if (!doubtful || count >= plan.maxProbesWhenDoubtful) break;
    }
    if (stopped || deadline != null && clock.nowUs() > deadline) break;
    if (estimator.converged(
        targetUs: plan.targetUs, evidenceUs: plan.evidenceUs)) {
      break;
    }

    try {
      await prober.prepare();
      final sendAt =
          estimator.planNextSend(clock.nowUs(), evidenceUs: plan.evidenceUs);
      if (deadline != null && sendAt > deadline) break;
      estimator.add(await prober.send(sendAt));
      failures = 0;
      if (_looksFrozen(estimator.probes)) {
        throw const SyncException(SyncFailure.staleDate);
      }
      onProgress?.call(estimator);
    } on SyncException catch (e) {
      if (e.reason == SyncFailure.staleDate || e.reason == SyncFailure.noDate) {
        rethrow;
      }
      lastError = e;
      failures++;
      if (failures >= plan.maxFailures) break;
    }
  }

  if (estimator.isEmpty) {
    throw lastError ?? const SyncException(SyncFailure.timeout);
  }
  return estimator;
}

/// 2초 넘게 지켜봤는데 `Date`가 한 번도 바뀌지 않았다면 캐시된 응답입니다.
bool _looksFrozen(List<DateProbe> probes) {
  if (probes.length < 3) return false;
  final dates = probes.map((p) => p.dateUs);
  final elapsed = probes.last.sentUs - probes.first.receivedUs;
  return elapsed > 2200000 && dates.reduce(math.max) == dates.reduce(math.min);
}
