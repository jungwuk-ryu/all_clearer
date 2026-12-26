import 'dart:math' as math;

/// 어떤 시계(서버, 표준시, 기기)를 단조 시계 위에서 읽는 방법.
///
/// `시각(µs, epoch) = 단조시계(µs) + offsetUs`
///
/// 측정한 순간의 오차 한계([errorUs])와 함께 보관하고, 시간이 지날수록 수정
/// 발진기의 흐름([driftPpm])만큼 오차를 넓혀서 정직하게 보여줍니다.
class ClockFix {
  const ClockFix({
    required this.offsetUs,
    required this.errorUs,
    required this.measuredAtUs,
    this.driftPpm = 20,
  });

  final int offsetUs;

  /// 측정 당시의 오차 한계(±).
  final int errorUs;

  /// 측정이 끝난 단조 시각.
  final int measuredAtUs;

  /// 스마트폰 수정 발진기의 보수적인 상대 오차. 20ppm = 1분에 1.2ms.
  final double driftPpm;

  int timeAt(int monotonicUs) => monotonicUs + offsetUs;

  int monotonicAt(int epochUs) => epochUs - offsetUs;

  int errorAt(int monotonicUs) {
    final age = math.max(0, monotonicUs - measuredAtUs);
    return errorUs + (age * driftPpm / 1e6).round();
  }

  Duration ageAt(int monotonicUs) =>
      Duration(microseconds: math.max(0, monotonicUs - measuredAtUs));

  ClockFix shifted(int deltaUs) => ClockFix(
        offsetUs: offsetUs + deltaUs,
        errorUs: errorUs,
        measuredAtUs: measuredAtUs,
        driftPpm: driftPpm,
      );

  @override
  String toString() =>
      'ClockFix(offset: ${offsetUs / 1000}ms, ±${(errorUs / 1000).toStringAsFixed(1)}ms)';
}

/// 정수 마이크로초 구간. `lo < hi`이면 유효합니다.
class UsInterval {
  const UsInterval(this.lo, this.hi);

  final int lo;
  final int hi;

  int get width => hi - lo;
  int get mid => lo + (hi - lo) ~/ 2;
  bool get isValid => lo < hi;

  bool contains(int v) => v >= lo && v <= hi;

  UsInterval inflate(int by) => UsInterval(lo - by, hi + by);

  UsInterval shift(int by) => UsInterval(lo + by, hi + by);

  UsInterval intersect(UsInterval other) =>
      UsInterval(math.max(lo, other.lo), math.min(hi, other.hi));

  @override
  String toString() =>
      '[${(lo / 1000).toStringAsFixed(1)}, ${(hi / 1000).toStringAsFixed(1)}]ms';
}

/// [consensus]의 결과.
class Consensus {
  const Consensus(this.interval, this.votes, this.total);

  final UsInterval interval;

  /// [interval]을 지지한 측정의 수.
  final int votes;
  final int total;

  double get agreement => total == 0 ? 0 : votes / total;
}

/// Marzullo 알고리즘: 가장 많은 측정이 동의하는 구간을 찾습니다.
///
/// 단순 교집합은 측정 하나만 틀려도 비어 버리지만, 이 방법은 시계가 어긋난 서버
/// 한 대나 튀는 측정 몇 개를 투표로 걸러냅니다. 표가 같으면 더 좁은 구간을 고르고,
/// 그마저 같으면 [preferLater]에 따라 고릅니다(HTTP Date는 캐시 때문에 '늦게'만
/// 틀리므로 더 늦은 쪽을 믿는 편이 안전합니다).
Consensus? consensus(List<UsInterval> intervals, {bool preferLater = true}) {
  final valid = intervals.where((i) => i.isValid).toList();
  if (valid.isEmpty) return null;
  final edges = <(int, int)>[
    for (final i in valid) ...[(i.lo, -1), (i.hi, 1)],
  ]..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));

  var count = 0;
  var bestCount = 0;
  UsInterval? best;
  for (var e = 0; e < edges.length; e++) {
    count -= edges[e].$2;
    if (edges[e].$2 != -1 || e + 1 >= edges.length) continue;
    final candidate = UsInterval(edges[e].$1, edges[e + 1].$1);
    if (count > bestCount) {
      bestCount = count;
      best = candidate;
    } else if (count == bestCount && best != null) {
      final narrower = candidate.width < best.width;
      final sameWidth = candidate.width == best.width;
      if (narrower || (sameWidth && preferLater)) best = candidate;
    }
  }
  return best == null ? null : Consensus(best, bestCount, valid.length);
}
