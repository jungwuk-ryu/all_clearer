import 'dart:math' as math;

import 'package:allclearer/app/core/time/boundary_estimator.dart';
import 'package:allclearer/app/core/time/boundary_sampler.dart';
import 'package:allclearer/app/core/time/monotonic_clock.dart';

/// 1초 해상도의 Date만 알려주는 가상 서버.
class SimServer implements DateProber {
  SimServer({
    required this.clock,
    required this.random,
    required this.thetaUs,
    this.upUs = 12000,
    this.downUs = 9000,
    this.processingUs = 1500,
    this.jitterUs = 2500,
    this.spikeChance = 0.06,
    this.skews = const [0],
    this.cacheUs = 0,
    this.lossChance = 0,
    this.lagUs = 0,
  });

  final ManualClock clock;
  final math.Random random;
  final int thetaUs;
  final int upUs;
  final int downUs;
  final int processingUs;
  final int jitterUs;
  final double spikeChance;

  /// 로드밸런서 뒤 서버들의 시계 차이.
  final List<int> skews;

  /// 응답을 이 시간 동안 캐시해 두고 되풀이하는 서버.
  final int cacheUs;
  final double lossChance;

  /// Date 문자열을 만들어 두고 이 시간만큼 재사용하는 서버(일부 WAS)의 지연.
  final int lagUs;
  int requests = 0;
  int? _cached;
  int _cachedUntil = 0;

  int _jitter() {
    // 지연은 한쪽으로만 늘어나는 꼬리를 가집니다.
    final e = -math.log(1 - random.nextDouble()) * jitterUs;
    final spike = random.nextDouble() < spikeChance ? random.nextInt(180000) : 0;
    return e.round() + spike;
  }

  @override
  Future<void> prepare() async => clock.us += 300;

  @override
  Future<DateProbe> send(int sendAtUs) async {
    requests++;
    // 타이머와 이벤트 루프의 오차.
    clock.us = math.max(clock.us, sendAtUs) + random.nextInt(400);
    final sent = clock.us;
    if (random.nextDouble() < lossChance) {
      clock.us += 3000000;
      throw const SyncException(SyncFailure.timeout);
    }
    final stamped = sent + upUs + _jitter() + processingUs;
    final server = stamped + thetaUs + skews[random.nextInt(skews.length)];
    final lag = lagUs == 0 ? 0 : random.nextInt(lagUs);
    var date = ((server - lag) ~/ 1000000) * 1000000;
    if (cacheUs > 0) {
      if (stamped >= _cachedUntil) {
        _cached = date;
        _cachedUntil = stamped + cacheUs;
      }
      date = _cached!;
    }
    clock.us = stamped + downUs + _jitter();
    return DateProbe(sentUs: sent, receivedUs: clock.us, dateUs: date);
  }

  /// 요청이 서버에 닿기까지 걸리는 전형적인 시간을 더한 오프셋.
  int get typicalArrivalOffset => thetaUs + upUs + (jitterUs * math.ln2).round();
}

class Trial {
  Trial(this.server, this.elapsedUs, this.result);

  final SimServer server;
  final int elapsedUs;
  final BoundaryEstimate result;

  int get clockError => (result.clockOffsetUs - server.thetaUs).abs();
  int get arrivalError =>
      (result.arrivalOffsetUs - server.typicalArrivalOffset).abs();
}

Future<Trial> runTrial(
  int seed, {
  SimServer Function(ManualClock clock, math.Random random, int theta)? build,
  SamplingPlan plan = const SamplingPlan(),

  /// 참이면 표준시(±4ms)를 미리 알고 시작합니다.
  bool withPrior = false,

  /// 서버 시계가 표준시보다 앞선 정도.
  int skewFromStandardUs = 0,
}) async {
  final random = math.Random(seed);
  final clock = ManualClock(random.nextInt(1 << 30));
  final standard = 1790000000000000 + random.nextInt(1000000000);
  final theta = standard + skewFromStandardUs;
  final server =
      (build ?? (c, r, t) => SimServer(clock: c, random: r, thetaUs: t))(
          clock, random, theta);
  final start = clock.us;
  final estimator = await sampleBoundary(
    clock: clock,
    prober: server,
    networkRttUs: server.upUs + server.downUs + random.nextInt(3000),
    plan: withPrior
        ? plan.copyWith(targetUs: 16000, guesses: [
            ClockGuess(
              offsetUs: standard + random.nextInt(8000) - 4000,
              errorUs: 5000,
            ),
          ])
        : plan,
  );
  return Trial(server, clock.us - start, estimator.estimate()!);
}

int percentile(List<int> values, double p) {
  final sorted = [...values]..sort();
  return sorted[((sorted.length - 1) * p).round()];
}
