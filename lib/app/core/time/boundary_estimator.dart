import 'dart:math' as math;
import 'dart:typed_data';

import 'clock_fix.dart';

/// HTTP 요청 한 번의 기록.
///
/// 서버는 응답을 만든 시각을 `Date` 헤더에 **초 단위로만** 적습니다. 그래서 요청
/// 한 번으로는 1초 안쪽을 알 수 없지만, 언제 보냈고([sentUs]) 언제 받았는지
/// ([receivedUs])를 함께 알면 서버 시계가 있을 수 있는 구간을 잘라낼 수 있습니다.
class DateProbe {
  const DateProbe({
    required this.sentUs,
    required this.receivedUs,
    required this.dateUs,
  });

  /// 요청을 보내기 직전의 단조 시각.
  final int sentUs;

  /// 응답 헤더를 받은 직후의 단조 시각.
  final int receivedUs;

  /// `Date` 헤더 값(epoch µs, 항상 초 단위로 떨어짐).
  final int dateUs;

  int get rttUs => receivedUs - sentUs;

  /// 서버 시계 오프셋 θ가 있을 수 있는 구간. 네트워크가 어떻든 틀리지 않습니다.
  UsInterval get clockBounds =>
      UsInterval(dateUs - receivedUs, dateUs + _second - sentUs);

  /// 도착 오프셋 φ가 있을 수 있는 구간. (보낸 시각 + φ = 서버가 시각을 찍은 순간)
  UsInterval get arrivalBounds =>
      UsInterval(dateUs - sentUs, dateUs + _second - sentUs);
}

const _second = 1000000;

/// 서버 시계가 있을 법한 자리에 대한 사전 지식 하나.
///
/// 대부분의 예매 서버는 표준시에 맞춰져 있습니다. 그래서 "표준시와 같을 것"이라고
/// 가정하고 그 자리를 먼저 찔러 보면 훨씬 적은 요청으로 확인할 수 있습니다. 가정이
/// 틀렸다면(서버 시계가 정말 어긋나 있다면) 측정값이 가정을 이깁니다.
class ClockGuess {
  const ClockGuess({
    required this.offsetUs,
    required this.errorUs,
    this.weight = .7,
  });

  /// 예상하는 서버 시계 − 단조 시계.
  final int offsetUs;
  final int errorUs;

  /// 이 예상이 맞을 확률. 모두 더해 1보다 작아야 하고, 나머지는 "어디든 가능"에
  /// 돌아갑니다.
  final double weight;
}

/// [BoundaryEstimator]가 내놓는 결론.
class BoundaryEstimate {
  const BoundaryEstimate({
    required this.clockOffsetUs,
    required this.errorUs,
    required this.maxErrorUs,
    required this.bracketUs,
    required this.arrivalOffsetUs,
    required this.arrivalErrorUs,
    required this.minRttUs,
    required this.medianRttUs,
    required this.jitterUs,
    required this.agreement,
    required this.samples,
  });

  /// 서버 시계 = 단조 시계 + [clockOffsetUs].
  final int clockOffsetUs;

  /// 예상 오차(±). 열에 아홉 번 이상은 이 안에 있습니다.
  final int errorUs;

  /// 이론적인 한계(±). 가는 길과 오는 길이 아무리 달라도 넘지 않습니다.
  final int maxErrorUs;

  /// 가정 없이 측정값만으로 초가 바뀌는 순간을 가둔 폭.
  final int bracketUs;

  /// 지금 보낸 요청이 서버에 닿는 서버 시각 = 단조 시계 + [arrivalOffsetUs].
  ///
  /// 왕복 시간을 반으로 나누는 추정이 아니라, 서버가 실제로 찍은 시각에서 역산한
  /// 값입니다. 그래서 길이 비대칭인 LTE·5G에서도 정확합니다.
  final int arrivalOffsetUs;
  final int arrivalErrorUs;

  final int minRttUs;
  final int medianRttUs;

  /// 왕복 시간의 흔들림(중앙값 절대 편차).
  final int jitterUs;

  /// 결론과 모순되지 않는 측정의 비율.
  final double agreement;
  final int samples;
}

/// 서버의 "초가 바뀌는 순간"을 찾아 밀리초 단위의 시계를 복원합니다.
///
/// 서버 시각이 정확히 `k초`가 되는 순간에 닿도록 요청을 보내면, 돌아온 Date가
/// `k−1`인지 `k`인지로 추정이 이른지 늦은지 알 수 있습니다. 답은 가끔 틀립니다.
/// 요청이 도중에 밀리기도 하고, 시계가 어긋난 서버가 섞여 있거나, Date를 1초쯤
/// 캐시하는 서버도 있기 때문입니다. 그래서 단순한 이분 탐색 대신 모든 측정을
/// 확률로 합치고, 남은 확률의 한가운데를 다음 과녁으로 삼습니다.
/// (probabilistic bisection)
class BoundaryEstimator {
  BoundaryEstimator({this.guesses = const [], this.networkRttUs});

  final List<ClockGuess> guesses;

  /// TCP 연결로 잰 순수 네트워크 왕복. HTTP 왕복에 섞인 서버의 처리 시간을
  /// 떼어낼 때 씁니다.
  final int? networkRttUs;

  final List<DateProbe> _probes = [];
  _Posterior? _cached;

  List<DateProbe> get probes => List.unmodifiable(_probes);
  bool get isEmpty => _probes.isEmpty;

  /// 초가 넘어가는 것을 보았는지. 캐시에 담긴 응답은 몇 번을 읽어도 같은 `Date`를
  /// 내놓으므로, 그 전까지 읽은 것은 시계라고 믿을 수 없습니다.
  bool get hasTicked => _probes.any((p) => p.dateUs != _probes.first.dateUs);

  void add(DateProbe probe) {
    _probes.add(probe);
    _cached = null;
  }

  int get minRttUs =>
      _probes.isEmpty ? 0 : _probes.map((p) => p.rttUs).reduce(math.min);

  int get _medianRttUs => _median([for (final p in _probes) p.rttUs]);

  int get _jitterUs {
    final median = _medianRttUs;
    return _median([for (final p in _probes) (p.rttUs - median).abs()]);
  }

  int get _networkUs {
    final http = minRttUs;
    final network = networkRttUs;
    return network == null || network <= 0 ? http : math.min(network, http);
  }

  int get _processingUs => minRttUs - _networkUs;

  _Posterior get _posterior => _cached ??= _Posterior.from(
        _probes,
        minRttUs: minRttUs,
        peaks: [
          for (final g in guesses)
            (
              center: g.offsetUs + _networkUs ~/ 2 + _processingUs,
              sigma: 6000 + g.errorUs * .5 + _networkUs * .08,
              weight: g.weight,
            ),
        ],
      );

  /// 측정값만으로 확실히 말할 수 있는 도착 구간(표준시 가정 제외).
  UsInterval? get _evidence {
    final limit = minRttUs + math.max(15000, minRttUs ~/ 2);
    return consensus([
      for (final p in _probes)
        if (p.rttUs <= limit) p.arrivalBounds,
    ])?.interval;
  }

  /// 다음 요청을 보낼 단조 시각.
  ///
  /// 확률의 중앙을 겨냥하되, 아직 넓게 퍼져 있을 때는 중앙 근처에서 가장 빨리 보낼
  /// 수 있는 때를 골라 기다리는 시간을 줄입니다.
  int planNextSend(int nowUs, {int guardUs = 6000, required int evidenceUs}) {
    final earliest = nowUs + guardUs;
    if (_probes.isEmpty) return earliest;
    final posterior = _posterior;
    var pLo = posterior.quantile(.5);
    var pHi = pLo;

    final q10 = posterior.quantile(.1);
    final q90 = posterior.quantile(.9);
    final evidence = _evidence!;
    if (q90 - q10 > math.max(60000, minRttUs)) {
      pLo = posterior.quantile(.35);
      pHi = posterior.quantile(.65);
    } else if (evidence.width > evidenceUs &&
        q90 - q10 < evidence.width ~/ 2) {
      // 가정만으로 좁혀진 상태: 양쪽 바깥을 직접 찔러 실제로 그런지 확인합니다.
      final below = q10 - evidence.lo;
      final above = evidence.hi - q90;
      final edge = above > below ? q90 + 4000 : q10 - 4000;
      pLo = pHi = edge.clamp(evidence.lo + 1000, evidence.hi - 1000);
    }
    final k = ((earliest + pLo) / _second).ceil();
    return math.max(earliest, k * _second - pHi);
  }

  /// 충분히 좁혀졌는지. 가정이 아니라 측정값으로 양쪽이 모두 막혀 있어야 합니다.
  ///
  /// 한 초의 처음과 끝을 읽으면 넘어가는 것을 보지 않고도 좁혀집니다. 그래도 캐시된
  /// 응답이 아닌지는 한 번 더 물어봐야 압니다.
  bool converged({required int targetUs, required int evidenceUs}) {
    if (_probes.length < 4 || !hasTicked) return false;
    final posterior = _posterior;
    return posterior.quantile(.9) - posterior.quantile(.1) <= targetUs &&
        _evidence!.width <= evidenceUs;
  }

  /// 네트워크가 어떻든 서버 시계가 벗어날 수 없는 구간.
  UsInterval? get clockBounds =>
      consensus([for (final p in _probes) p.clockBounds])?.interval;

  BoundaryEstimate? estimate() {
    if (_probes.isEmpty) return null;
    final bounds = clockBounds;
    if (bounds == null) return null;
    final posterior = _posterior;
    final stamp = posterior.quantile(.5);
    final halfWidth = (posterior.quantile(.9) - posterior.quantile(.1)) ~/ 2;
    final network = _networkUs;
    final jitter = _jitterUs;
    final excess = math.max(0, _medianRttUs - minRttUs);

    final offset = stamp - _processingUs - network ~/ 2;
    final maxError = math.max(
      bounds.hi - offset,
      offset - bounds.lo,
    );
    final agree = _probes.where((p) {
      final slack = 3000 + (p.rttUs - minRttUs);
      return p.arrivalBounds.inflate(slack).contains(stamp);
    }).length;

    return BoundaryEstimate(
      clockOffsetUs: offset,
      errorUs: math.min(
        halfWidth + (network * .16).round() + 1000,
        math.max(maxError, 1000),
      ),
      maxErrorUs: math.max(maxError, halfWidth),
      bracketUs: _evidence!.width,
      arrivalOffsetUs: stamp - _processingUs + excess ~/ 2,
      arrivalErrorUs: halfWidth + jitter ~/ 2 + 500,
      minRttUs: minRttUs,
      medianRttUs: _medianRttUs,
      jitterUs: jitter,
      agreement: agree / _probes.length,
      samples: _probes.length,
    );
  }
}

/// 도착 오프셋 φ의 확률 분포. 1ms 격자 위에서 계산하고 사이는 보간합니다.
class _Posterior {
  _Posterior._(this._originUs, this._cumulative);

  factory _Posterior.from(
    List<DateProbe> probes, {
    required int minRttUs,
    required List<({int center, double sigma, double weight})> peaks,
  }) {
    final center = _median([for (final p in probes) p.arrivalBounds.mid]);
    final origin = center - _halfSpanUs;
    const cells = 2 * _halfSpanUs ~/ _stepUs + 1;
    final mass = Float64List(cells);

    // 정규분포(예상한 자리들) + 균등분포(어디든 가능).
    final uniform =
        (1 - peaks.fold(0.0, (sum, p) => sum + p.weight)) / (2 * _halfSpanUs);
    for (var i = 0; i < cells; i++) {
      final phi = origin + i * _stepUs;
      var m = uniform;
      for (final peak in peaks) {
        final z = (phi - peak.center) / peak.sigma;
        m += peak.weight * math.exp(-.5 * z * z) / (peak.sigma * 2.5066);
      }
      mass[i] = m * _halfSpanUs;
    }

    for (final p in probes) {
      // 왕복이 최솟값보다 길었던 만큼은 가는 길에서 밀렸을 수도 있습니다.
      final slack = (p.rttUs - minRttUs + 1500).toDouble();
      final first = (p.dateUs - p.sentUs - origin).toDouble();
      for (var i = 0; i < cells; i++) {
        // 이 φ가 맞다면 [early]만큼은 더 늦게 도착했어야 이 Date가 나옵니다.
        final early = first - i * _stepUs;
        final from = early > 0 ? early : 0.0;
        final to = early + _second < slack ? early + _second : slack;
        final fit = to > from ? (to - from) / slack : 0.0;
        // 어긋난 답이 나올 확률. Date가 앞서는 일(시계가 빠른 서버)은 드물고,
        // 뒤처지는 일(Date 캐시, 시계가 느린 서버)은 비교적 흔합니다.
        final miss = early > 0 ? .02 : .06;
        mass[i] *= (1 - miss) * fit + miss;
      }
    }

    var sum = 0.0;
    for (var i = 0; i < cells; i++) {
      sum += mass[i];
      mass[i] = sum;
    }
    return _Posterior._(origin, mass);
  }

  static const _halfSpanUs = 1100000;
  static const _stepUs = 1000;

  final int _originUs;
  final Float64List _cumulative;

  int quantile(double q) {
    final target = _cumulative.last * q;
    var lo = 0;
    var hi = _cumulative.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_cumulative[mid] < target) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    final below = lo == 0 ? 0.0 : _cumulative[lo - 1];
    final inside = _cumulative[lo] - below;
    final fraction = inside <= 0 ? .5 : (target - below) / inside;
    return _originUs + ((lo - .5 + fraction) * _stepUs).round();
  }
}

int _median(List<int> values) {
  values.sort();
  final n = values.length;
  return n.isOdd ? values[n ~/ 2] : (values[n ~/ 2 - 1] + values[n ~/ 2]) ~/ 2;
}
