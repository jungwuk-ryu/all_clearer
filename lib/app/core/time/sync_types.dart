import 'dart:math' as math;

import 'boundary_estimator.dart';
import 'boundary_sampler.dart';
import 'clock_fix.dart';
import 'time_source.dart';

/// 측정이 진행되는 동안의 중간 상황.
class SyncProgress {
  const SyncProgress({
    required this.requests,
    required this.errorUs,
    required this.rttUs,
    this.soFar,
  });

  final int requests;

  /// 지금까지 좁힌 예상 오차(±).
  final int errorUs;
  final int rttUs;

  /// 여기서 그만두면 남는 결과. 아직 믿을 만한 것이 없으면 비어 있습니다.
  final SiteMeasurement? soFar;

  /// 읽던 것이 시계가 아니어서 버리고 처음부터 다시 잴 때의 상황.
  SyncProgress get discarded =>
      SyncProgress(requests: requests, errorUs: 500000, rttUs: rttUs);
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
    this.bracketUs = 0,
  });

  ServerReading.of(BoundaryEstimate estimate)
      : offsetUs = estimate.clockOffsetUs,
        errorUs = estimate.errorUs,
        maxErrorUs = estimate.maxErrorUs,
        bracketUs = estimate.bracketUs,
        requests = estimate.samples;

  /// 이 서버가 알려준 시각 − 단조 시계.
  final int offsetUs;
  final int errorUs;
  final int maxErrorUs;
  final int requests;

  /// 초가 바뀌는 순간을 가둔 폭.
  final int bracketUs;

  /// 초가 바뀌는 순간을 제대로 가두었는지.
  ///
  /// 대답이 한두 번 오다 끊기면 서버의 시각을 몇백 ms 폭으로밖에 모릅니다. 그런
  /// 값으로는 표준시와 같다고 말할 수 없습니다.
  bool get isSharp => bracketUs <= 120000;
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

  /// 다른 것보다 훨씬 흐릿하게 읽은 것을 빼고, 느린 시계부터 늘어놓은 것.
  List<ServerReading> get clear {
    final best = readings.map((r) => r.maxErrorUs).reduce(math.min);
    return [
      for (final r in readings)
        if (r.maxErrorUs <= best * 3 + 20000) r,
    ]..sort((a, b) => a.offsetUs.compareTo(b.offsetUs));
  }

  /// 연결마다 읽은 시계가 서로 벌어진 정도.
  int get spreadUs => clear.last.offsetUs - clear.first.offsetUs;

  /// 연결을 바꿔 가며 재도 늘 같은 시각을 알려 주는지.
  bool get isSteady => spreadUs <= 80000;

  /// 서버마다 조금씩 다른 시계의 가운데. 짝수라 가운데가 둘이면 더 또렷하게 읽은
  /// 쪽입니다.
  ServerReading get middle {
    final sorted = clear;
    final a = sorted[(sorted.length - 1) ~/ 2];
    final b = sorted[sorted.length ~/ 2];
    return a.maxErrorUs < b.maxErrorUs ? a : b;
  }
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

  /// 서버의 시각 '표시'가 0~1초 늦음. 시계 자체는 표준시로 봄.
  lagging,

  /// 서버 시계가 정말로 어긋나 있음. 서버 시계를 따름.
  skewed,

  /// 물어볼 때마다 다른 시각을 알려줌. 표준시를 따름.
  unstable,

  /// 표준시를 구하지 못했거나 너무 흐릿해서 비교할 수 없음. 서버가 알려준 시각을 따름.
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

  /// 서버를 재지 못했다면 그 이유. 먼저 재어 둔 것([site])이 있으면 그것을 이어서
  /// 씁니다.
  final SyncFailure? failure;

  /// 이 결과를 잰 단조 시각.
  int get measuredAtUs => site?.measuredAtUs ?? clock.measuredAtUs;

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
///
/// 서버가 한 대뿐이면 늦는 정도가 늘 같아서, 시계가 정말 느린 것과 구별되지 않습니다.
/// 그럴 때도 표시가 늦는 것으로 봅니다. 그런 프로그램이 흔하기도 하고, 잘못 봤을 때
/// 조금 일찍 누르는 쪽이 1초 늦는 쪽보다 덜 아픕니다.
///
/// [failure]는 [site]가 방금 잰 것이 아니라 먼저 재어 둔 것일 때, 이번에 재지 못한
/// 이유입니다.
SyncResult judgeClock(
  SiteSource source,
  SiteMeasurement site,
  StandardMeasurement? standard, {
  SyncFailure? failure,
}) {
  final readings = site.clear;
  final middle = site.middle;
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
        failure: failure,
      );

  if (standard == null) return result(ClockVerdict.unverified, serverClock);

  // 두 시계를 잰 때가 떨어져 있으면, 그사이 기기의 발진기가 흐른 만큼은 봐줍니다.
  final truth = standard.clock;
  final drifted = ClockFix(
    offsetUs: truth.offsetUs,
    errorUs: truth.errorUs +
        driftOver((site.measuredAtUs - truth.measuredAtUs).abs()),
    measuredAtUs: site.measuredAtUs,
  );
  if (readings.every((r) => matchesStandard(r, drifted))) {
    if (readings.any((r) => r.isSharp)) {
      // 서버보다 훨씬 흐릿한 표준시와는 견주나 마나입니다. 시간 서버가 막힌 곳에서
      // 겨우 구한 ±350ms로 세느니 ±7ms로 읽은 서버를 따릅니다.
      return truth.errorAt(site.measuredAtUs) > middle.maxErrorUs * 3 + 20000
          ? result(ClockVerdict.unverified, serverClock)
          : result(ClockVerdict.matched, truth);
    }
    // 다르다고 할 근거가 없을 뿐, 같다고 할 근거도 없습니다.
    return SyncResult(
      source: source,
      verdict: ClockVerdict.standardOnly,
      clock: truth,
      standard: standard,
      failure: failure ?? SyncFailure.timeout,
    );
  }

  int slackOf(ServerReading r) => r.maxErrorUs + drifted.errorUs;
  int gapOf(ServerReading r) => r.offsetUs - truth.offsetUs;
  final allBehind = readings.every((r) =>
      gapOf(r) <= slackOf(r) && gapOf(r) >= -maxDateLagUs - slackOf(r));
  if (allBehind) return result(ClockVerdict.lagging, truth);

  final slack = readings.map(slackOf).reduce(math.max);
  if (site.isSteady || site.spreadUs <= slack * 2) {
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
