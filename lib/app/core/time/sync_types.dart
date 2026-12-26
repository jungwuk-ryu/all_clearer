import 'dart:math' as math;

import 'boundary_sampler.dart';
import 'clock_fix.dart';
import 'time_source.dart';

/// 측정이 진행되는 동안의 중간 상황.
class SyncProgress {
  const SyncProgress({
    required this.requests,
    required this.errorUs,
    required this.rttUs,
  });

  final int requests;

  /// 지금까지 좁힌 예상 오차(±).
  final int errorUs;
  final int rttUs;
}

/// 연결 하나로 읽은 서버 시계.
///
/// 예매처는 대개 서버 여러 대로 돌아가고, 연결 하나는 그중 한 대에 붙습니다.
/// 그래서 연결을 새로 맺어 다시 재면 다른 서버의 시계를 볼 수 있습니다.
class ServerReading {
  const ServerReading({
    required this.offsetUs,
    required this.errorUs,
    required this.maxErrorUs,
    required this.requests,
  });

  /// 이 서버가 알려준 시각 − 단조 시계.
  final int offsetUs;
  final int errorUs;
  final int maxErrorUs;
  final int requests;
}

/// 사이트 한 곳을 측정한 결과. isolate 사이를 오가므로 단순한 값만 담습니다.
class SiteMeasurement {
  const SiteMeasurement({
    required this.readings,
    required this.measuredAtUs,
    required this.networkRttUs,
    required this.httpRttUs,
    required this.jitterUs,
    required this.agreement,
    required this.steps,
  });

  final List<ServerReading> readings;
  final int measuredAtUs;

  /// 서버까지의 순수한 왕복 시간.
  final int networkRttUs;

  /// 서버가 응답을 만드는 시간까지 포함한 왕복 시간.
  final int httpRttUs;
  final int jitterUs;
  final double agreement;

  /// 요청을 보낼 때마다 예상 오차가 줄어든 기록(±µs).
  final List<int> steps;

  int get requests => readings.fold(0, (sum, r) => sum + r.requests);
}

/// 표준시를 어떻게 구했는지.
enum StandardVia { ntp, https, relay }

class StandardMeasurement {
  const StandardMeasurement({
    required this.clock,
    required this.via,
    required this.servers,
    required this.agreed,
  });

  final ClockFix clock;
  final StandardVia via;

  /// 대답한 서버 수와 그중 의견이 일치한 서버 수.
  final int servers;
  final int agreed;
}

/// 서버가 알려준 시각을 표준시와 견주어 내린 판정.
enum ClockVerdict {
  /// 서버 시계가 표준시와 일치함.
  matched,

  /// 서버의 시각 '표시'가 늦게 갱신됨. 시계 자체는 표준시로 봄.
  lagging,

  /// 서버 시계가 정말로 어긋나 있음. 서버 시계를 따름.
  skewed,

  /// 물어볼 때마다 다른 시각을 알려줌. 표준시를 따름.
  unstable,

  /// 표준시를 구하지 못해 비교할 수 없음. 서버가 알려준 시각을 따름.
  unverified,

  /// 서버가 시각을 알려주지 않음. 표준시를 따름.
  standardOnly,

  /// 아무것도 구하지 못함. 기기 시계를 따름.
  deviceOnly,
}

/// 화면과 신호가 쓰는 최종 결과.
class SyncResult {
  const SyncResult({
    required this.source,
    required this.verdict,
    required this.clock,
    this.serverClock,
    this.site,
    this.standard,
    this.failure,
  });

  final TimeSource source;
  final ClockVerdict verdict;

  /// 화면에 보여줄 시계.
  final ClockFix clock;

  /// 서버가 `Date`로 알려준 그대로의 시계. 판정과 상관없이 따로 볼 수 있습니다.
  final ClockFix? serverClock;
  final SiteMeasurement? site;
  final StandardMeasurement? standard;

  /// 서버를 재지 못했다면 그 이유.
  final SyncFailure? failure;

  /// 서버가 알려준 시각이 표준시보다 빠른(+) 또는 느린(−) 정도.
  int? get serverAheadUs {
    final server = serverClock;
    final standard = this.standard;
    if (server == null || standard == null) return null;
    return server.offsetUs - standard.clock.offsetUs;
  }

  /// 서버까지 가는 데 걸리는 시간. 모르면 흔한 값(15ms)을 씁니다.
  int get oneWayUs => (site?.networkRttUs ?? 30000) ~/ 2;

  int get jitterUs => site?.jitterUs ?? 8000;

  /// 판정을 무시하고 특정 시계를 고정해서 보고 싶을 때.
  SyncResult pinnedTo(ClockBasis basis) {
    final ClockFix? pinned = switch (basis) {
      ClockBasis.auto => null,
      ClockBasis.server => serverClock,
      ClockBasis.standard => standard?.clock,
    };
    if (pinned == null) return this;
    return SyncResult(
      source: source,
      verdict: verdict,
      clock: pinned,
      serverClock: serverClock,
      site: site,
      standard: standard,
      failure: failure,
    );
  }
}

/// 어느 시계를 기준으로 삼을지. 보통은 [auto]로 충분합니다.
enum ClockBasis { auto, server, standard }

/// 지금 세고 있는 시계가 누구의 것인지.
enum ClockOwner { server, standard, device }

/// 서버의 `Date`와 표준시를 견주어 어느 시계를 믿을지 정합니다.
///
/// 실제 예매처들을 재 보면 대부분 표준시와 몇 ms 안에서 일치합니다. 문제는
/// 일부 서버입니다. 시각을 표시하는 문자열을 1초에 한 번만 갱신하는 서버는 시계가
/// 정확해도 `Date`가 0~1초씩 늦게 나오고, 그 정도가 서버마다 다릅니다. 이런 값을
/// 곧이곧대로 믿으면 "잴 때마다 다르고, 늘 조금씩 늦는" 시계가 됩니다.
SyncResult judgeClock(
  SiteSource source,
  SiteMeasurement site,
  StandardMeasurement? standard,
) {
  final sorted = [...site.readings]
    ..sort((a, b) => a.offsetUs.compareTo(b.offsetUs));
  final middle = sorted[sorted.length ~/ 2];
  final serverClock = ClockFix(
    offsetUs: middle.offsetUs,
    errorUs: middle.errorUs,
    measuredAtUs: site.measuredAtUs,
  );

  SyncResult result(ClockVerdict verdict, ClockFix clock) => SyncResult(
        source: source,
        verdict: verdict,
        clock: clock,
        serverClock: serverClock,
        site: site,
        standard: standard,
      );

  if (standard == null) return result(ClockVerdict.unverified, serverClock);

  final truth = standard.clock;
  final gaps = [for (final r in sorted) r.offsetUs - truth.offsetUs];
  final matched = sorted.every((r) => matchesStandard(r, truth));
  if (matched) return result(ClockVerdict.matched, truth);

  final slack = sorted.map((r) => r.maxErrorUs).reduce(math.max) +
      truth.errorUs;
  final allBehind = gaps.every((g) => g <= slack && g >= -maxDateLagUs - slack);
  if (allBehind) return result(ClockVerdict.lagging, truth);

  final spread = gaps.last - gaps.first;
  if (spread <= math.max(80000, slack * 2)) {
    return result(ClockVerdict.skewed, serverClock);
  }
  return result(ClockVerdict.unstable, truth);
}

/// `Date` 문자열을 재사용하는 서버가 늦을 수 있는 최대 시간.
const maxDateLagUs = 1050000;

/// 서버가 알려준 시각이 표준시와 다르다고 말할 근거가 없는지.
bool matchesStandard(ServerReading reading, ClockFix standard) =>
    (reading.offsetUs - standard.offsetUs).abs() <=
    reading.maxErrorUs + standard.errorUs + 2000;
