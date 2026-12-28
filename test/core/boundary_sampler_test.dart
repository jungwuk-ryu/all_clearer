import 'dart:async';
import 'dart:math' as math;

import 'package:allclearer/app/core/time/boundary_estimator.dart';
import 'package:allclearer/app/core/time/boundary_sampler.dart';
import 'package:allclearer/app/core/time/clock_fix.dart';
import 'package:allclearer/app/core/time/monotonic_clock.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/sim_server.dart';

typedef Build = SimServer Function(
    ManualClock clock, math.Random random, int theta);

Future<List<Trial>> trials(
  int count, {
  Build? build,
  bool withPrior = false,
  int skew = 0,
}) async =>
    [
      for (var seed = 0; seed < count; seed++)
        await runTrial(seed,
            build: build, withPrior: withPrior, skewFromStandardUs: skew),
    ];

int p50(Iterable<int> v) => percentile(v.toList(), .5);
int p95(Iterable<int> v) => percentile(v.toList(), .95);

void main() {
  test('1초 단위 Date만으로 서버 시계와 도착 시각을 몇 ms 안으로 복원한다', () async {
    final all = await trials(150);
    // ignore: avoid_print
    print('시계 p50=${p50(all.map((t) => t.clockError)) / 1000}ms '
        'p95=${p95(all.map((t) => t.clockError)) / 1000}ms | '
        '도착 p50=${p50(all.map((t) => t.arrivalError)) / 1000}ms '
        'p95=${p95(all.map((t) => t.arrivalError)) / 1000}ms | '
        '요청 p50=${p50(all.map((t) => t.server.requests))} | '
        '소요 p50=${p50(all.map((t) => t.elapsedUs)) / 1e6}s');
    expect(p50(all.map((t) => t.clockError)), lessThan(3000));
    expect(p95(all.map((t) => t.clockError)), lessThan(8000));
    expect(p95(all.map((t) => t.arrivalError)), lessThan(8000));
    expect(all.map((t) => t.server.requests).reduce(math.max),
        lessThanOrEqualTo(14));
  });

  test('표준시를 알고 시작하면 훨씬 적은 요청으로 확인한다', () async {
    final all = await trials(150, withPrior: true);
    expect(p50(all.map((t) => t.server.requests)), lessThanOrEqualTo(6));
    expect(p95(all.map((t) => t.clockError)), lessThan(12000));
  });

  test('표준시와 다른 서버는 가정에 끌려가지 않고 실제 값을 찾는다', () async {
    for (final skew in [-700000, 60000, 5000000]) {
      final all = await trials(60, withPrior: true, skew: skew);
      expect(p95(all.map((t) => t.clockError)), lessThan(16000),
          reason: '표준시와 ${skew / 1000}ms 차이');
    }
  });

  test('표시하는 예상 오차(±)는 실제 오차를 거의 항상 포함한다', () async {
    final environments = <String, Build>{
      'wifi': (c, r, t) => SimServer(clock: c, random: r, thetaUs: t),
      'lte': (c, r, t) => SimServer(
          clock: c,
          random: r,
          thetaUs: t,
          upUs: 28000,
          downUs: 14000,
          jitterUs: 6000,
          spikeChance: .12),
      'oversea': (c, r, t) => SimServer(
          clock: c, random: r, thetaUs: t, upUs: 90000, downUs: 85000),
    };
    for (final MapEntry(:key, :value) in environments.entries) {
      final all = await trials(100, build: value);
      final covered =
          all.where((t) => t.clockError <= t.result.errorUs).length;
      final hard = all.where((t) => t.clockError <= t.result.maxErrorUs).length;
      expect(covered, greaterThanOrEqualTo(93), reason: key);
      expect(hard, greaterThanOrEqualTo(99), reason: key);
    }
  });

  test('올리는 길이 내리는 길보다 훨씬 느려도 도착 시각은 정확하다', () async {
    final all = await trials(
      100,
      build: (c, r, t) => SimServer(
          clock: c, random: r, thetaUs: t, upUs: 45000, downUs: 8000),
    );
    // 왕복 53ms를 반으로 나누는 방식이라면 18ms 넘게 틀리는 상황입니다.
    expect(p50(all.map((t) => t.arrivalError)), lessThan(4000));
    expect(p95(all.map((t) => t.arrivalError)), lessThan(12000));
  });

  test('페이지를 만드는 데 오래 걸리는 서버도 네트워크 시간과 구분한다', () async {
    final all = await trials(
      100,
      build: (c, r, t) =>
          SimServer(clock: c, random: r, thetaUs: t, processingUs: 120000),
    );
    expect(p50(all.map((t) => t.arrivalError)), lessThan(5000));
  });

  test('시계가 어긋난 서버가 섞여 있어도 대개 다수의 시계를 따른다', () async {
    final all = await trials(
      100,
      withPrior: true,
      build: (c, r, t) => SimServer(
          clock: c, random: r, thetaUs: t, skews: const [0, 0, 0, 0, 480000]),
    );
    expect(p50(all.map((t) => t.clockError)), lessThan(8000));
  });

  test('요청이 자주 유실되는 환경에서도 끝까지 결과를 낸다', () async {
    var ok = 0;
    for (var seed = 0; seed < 60; seed++) {
      try {
        final t = await runTrial(seed,
            build: (c, r, t) =>
                SimServer(clock: c, random: r, thetaUs: t, lossChance: .12));
        if (t.clockError < 20000) ok++;
      } on SyncException {
        // 처음부터 세 번 연달아 유실되면 실패로 알리는 것이 맞습니다.
      }
    }
    expect(ok, greaterThanOrEqualTo(55));
  });

  test('캐시된 응답은 시계로 쓰지 않는다', () async {
    await expectLater(
      runTrial(7,
          build: (c, r, t) =>
              SimServer(clock: c, random: r, thetaUs: t, cacheUs: 1 << 50)),
      throwsA(isA<SyncException>()
          .having((e) => e.reason, 'reason', SyncFailure.staleDate)),
    );
  });

  test('재는 사이에 새로 캐시되어 Date가 한 번 넘어가도 속지 않는다', () async {
    for (var seed = 0; seed < 40; seed++) {
      await expectLater(
        runTrial(seed,
            withPrior: seed.isEven,
            build: (c, r, t) => SimServer(
                clock: c,
                random: r,
                thetaUs: t,
                cacheUs: 3000000 + r.nextInt(5000000))),
        throwsA(isA<SyncException>()
            .having((e) => e.reason, 'reason', SyncFailure.staleDate)),
      );
    }
  });

  group('도중에 그만두면', () {
    /// 요청을 [after]번 보내고 그만둡니다.
    Future<(SimServer, BoundaryEstimator?)> stop(int seed, int after) async {
      final clock = ManualClock(5000000);
      final server = SimServer(
          clock: clock,
          random: math.Random(seed),
          thetaUs: 1790000000000000 + seed * 137000);
      final enough = Completer<void>();
      try {
        final read = await sampleBoundary(
          clock: clock,
          prober: server,
          enough: enough.future,
          onProgress: (e) {
            if (e.probes.length == after) enough.complete();
          },
        );
        return (server, read);
      } on SyncException catch (e) {
        expect(e.reason, SyncFailure.timeout);
        return (server, null);
      }
    }

    test('다음 요청을 보내지 않는다', () async {
      for (var seed = 0; seed < 20; seed++) {
        final (server, _) = await stop(seed, 4);
        expect(server.requests, 4);
      }
    });

    test('초가 넘어가는 것을 보지 못한 것은 결과로 치지 않는다', () async {
      var unseen = 0;
      for (var seed = 0; seed < 40; seed++) {
        final (_, read) = await stop(seed, 2);
        if (read == null) {
          unseen++;
        } else {
          expect(read.probes.first.dateUs, isNot(read.probes.last.dateUs));
        }
      }
      expect(unseen, inInclusiveRange(5, 35));
    });
  });

  group('consensus', () {
    test('틀린 측정 하나를 투표로 걸러낸다', () {
      final c = consensus(const [
        UsInterval(0, 100),
        UsInterval(20, 120),
        UsInterval(40, 90),
        UsInterval(500, 600),
      ])!;
      expect((c.interval.lo, c.interval.hi), (40, 90));
      expect(c.votes, 3);
      expect(c.agreement, .75);
    });

    test('유효한 구간이 없으면 null', () {
      expect(consensus(const []), isNull);
      expect(consensus(const [UsInterval(5, 5)]), isNull);
    });
  });

  test('오차 한계는 시간이 흐를수록 넓어진다', () {
    const fix =
        ClockFix(offsetUs: 10, errorUs: 5000, measuredAtUs: 0);
    expect(fix.errorAt(0), 5000);
    expect(fix.errorAt(60 * 1000000), 6200);
    expect(fix.timeAt(100), 110);
    expect(fix.monotonicAt(110), 100);
  });
}
