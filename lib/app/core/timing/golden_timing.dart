import 'dart:math' as math;

import 'tap_profile.dart';

/// 예매 버튼이 열리는 방식. 일찍 눌렀을 때 잃는 시간이 저마다 다릅니다.
enum OpenStyle {
  /// 시간이 되면 화면의 버튼이 저절로 켜집니다. 일찍 누른 탭은 무시되지만, 되풀이해
  /// 누르면 비정상 접속으로 막는 곳이 있습니다.
  button('버튼이 저절로 켜져요', '한 번만 누르세요. 제때 안 켜지면 새로고침하세요.', '누르세요', 180000),

  /// 새로고침해야 버튼이 나타납니다. 일찍 하면 한 번 더 새로고침해야 합니다.
  reload('새로고침해야 열려요', '오픈 직후에 새로고침이 닿도록 맞춰요.', '새로고침하세요', 450000),

  /// 일찍 누르면 "아직 시간이 아닙니다" 알림이 뜹니다.
  strict('일찍 누르면 경고가 떠요', '절대 이르지 않게 조금 더 여유를 둬요.', '누르세요', 1100000);

  const OpenStyle(this.label, this.hint, this.act, this.earlyPenaltyUs);

  final String label;
  final String hint;

  /// 신호에 맞춰 할 일.
  final String act;

  /// 일찍 눌렀을 때 다시 누르기까지 잃는 시간.
  final int earlyPenaltyUs;
}

/// 이론상 가장 유리한 순간을 계산한 결과. 모든 값은 오픈 시각 기준입니다.
class GoldenTiming {
  const GoldenTiming({
    required this.beatUs,
    required this.tapUs,
    required this.marginUs,
    required this.travelUs,
    required this.lagUs,
    required this.habitUs,
    required this.nudgeUs,
    required this.sigmaUs,
    required this.earlyRisk,
    required this.expectedDelayUs,
  });

  /// 보정하지 않고 오픈 시각에 그대로 맞춘 신호.
  const GoldenTiming.plain({this.nudgeUs = 0})
      : beatUs = nudgeUs,
        tapUs = nudgeUs,
        marginUs = 0,
        travelUs = 0,
        lagUs = 0,
        habitUs = 0,
        sigmaUs = 0,
        earlyRisk = 0,
        expectedDelayUs = 0;

  /// 마지막 신호(공이 선에 닿고 소리가 나는 순간)를 울릴 시각.
  final int beatUs;

  /// 버튼이 실제로 눌려야 하는 시각.
  final int tapUs;

  /// 오픈보다 먼저 도착하지 않도록 두는 여유.
  final int marginUs;

  /// 누른 신호가 서버까지 가는 시간. 그만큼 미리 누릅니다.
  final int travelUs;

  /// 서버까지 가는 시간만큼 미리 누를 수 없어서 늦어지는 만큼. 버튼이 켜져야 누를 수
  /// 있는 곳에서만 생깁니다.
  final int lagUs;

  /// 손끝의 버릇. 신호보다 늦게 누르는 사람이면 양수입니다.
  final int habitUs;

  /// 사용자가 직접 더한 값.
  final int nudgeUs;

  /// 도착 시각이 흔들리는 정도(손끝 + 네트워크 + 시계).
  final int sigmaUs;

  /// 오픈보다 먼저 도착할 확률.
  final double earlyRisk;

  /// 오픈 후 서버에 닿기까지 예상되는 평균 시간.
  final int expectedDelayUs;

  /// 가장 유리한 순간을 계산합니다.
  ///
  /// 도착이 이르면 [OpenStyle.earlyPenaltyUs]만큼, 늦으면 늦은 만큼 손해입니다.
  /// 도착 오차가 정규분포 N(0, σ²)라면 여유 `m`의 기대 손해는
  /// `E[(X+m)⁺] + R·P(X+m<0)`이고, 미분하면 `Φ(z) = (R/σ)·φ(z)` (z = m/σ)에서
  /// 가장 작아집니다.
  static GoldenTiming compute({
    required OpenStyle style,
    required int oneWayUs,
    required int jitterUs,
    required int clockErrorUs,
    TapProfile? profile,
    int nudgeUs = 0,
  }) {
    // 화면에서 버튼이 켜져야 누를 수 있다면 미리 보내는 것이 불가능합니다.
    final waits = style == OpenStyle.button;
    final travel = waits ? 0 : oneWayUs;
    final lag = waits ? oneWayUs : 0;
    final user = (profile?.sigmaUs ?? _typicalSigmaUs).toDouble();
    // 화면의 ±는 90% 이상 범위라서 표준편차로는 절반쯤입니다.
    final clock = clockErrorUs / 1.8;
    final sigma =
        math.sqrt(user * user + jitterUs * jitterUs * 2.2 + clock * clock);
    final z = _bestZ(style.earlyPenaltyUs / sigma);
    final margin = (z * sigma).round();
    final habit = profile?.upBiasUs ?? (margin - travel);
    final tap = margin - travel + nudgeUs;
    // 직접 옮긴 만큼 이를 확률과 늦는 시간도 달라집니다.
    final aim = margin + nudgeUs;
    final reach = aim / sigma;
    return GoldenTiming(
      beatUs: tap - habit,
      tapUs: tap,
      marginUs: margin,
      travelUs: travel,
      lagUs: lag,
      habitUs: habit,
      nudgeUs: nudgeUs,
      sigmaUs: sigma.round(),
      earlyRisk: 1 - _cdf(reach),
      expectedDelayUs:
          (aim * _cdf(reach) + sigma * _pdf(reach)).round() + lag,
    );
  }

  /// 보정 전의 평범한 사람이 박자에 맞춰 누를 때의 흔들림.
  static const _typicalSigmaUs = 42000;
}

/// `Φ(z) = k·φ(z)`를 만족하는 z. k가 작으면(손해가 작으면) 여유를 두지 않습니다.
double _bestZ(double k) {
  if (k * _pdf(0) <= _cdf(0)) return 0;
  var lo = 0.0, hi = 6.0;
  for (var i = 0; i < 40; i++) {
    final mid = (lo + hi) / 2;
    if (k * _pdf(mid) > _cdf(mid)) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return lo;
}

double _pdf(double z) => math.exp(-z * z / 2) / math.sqrt(2 * math.pi);

/// 표준정규분포의 누적확률(Abramowitz–Stegun 7.1.26, 오차 1.5e-7 이하).
double _cdf(double z) {
  final x = z.abs() / math.sqrt2;
  final t = 1 / (1 + .3275911 * x);
  final poly = t *
      (.254829592 +
          t *
              (-.284496736 +
                  t * (1.421413741 + t * (-1.453152027 + t * 1.061405429))));
  final erf = 1 - poly * math.exp(-x * x);
  return z < 0 ? (1 - erf) / 2 : (1 + erf) / 2;
}
