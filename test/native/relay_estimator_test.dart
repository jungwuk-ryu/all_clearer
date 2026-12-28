@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:allclearer/app/core/time/boundary_estimator.dart';
import 'package:allclearer/app/core/time/monotonic_clock.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/sim_server.dart';

/// 웹 앱은 중계 함수(`functions/`)가 자바스크립트로 잰 값을 씁니다. 앱과 같은 답을
/// 내는지 실제로 돌려 맞춰 봅니다. `node`가 없는 컴퓨터에서는 건너뜁니다.
bool _hasNode() {
  try {
    return Process.runSync('node', ['--version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

const _main = r'''
const { BoundaryEstimator } = require("./functions/lib/estimator.js");
require("node:readline").createInterface({ input: process.stdin }).on("line", (line) => {
  const { guesses, networkRtt, probes, now } = JSON.parse(line);
  const e = new BoundaryEstimator(guesses, networkRtt);
  const next = [];
  for (const [i, probe] of probes.entries()) {
    e.add(probe);
    next.push(e.planNextSend(now[i], { evidenceTarget: 30000 }));
  }
  const converged = e.converged({ target: 16000, evidenceTarget: 30000 });
  console.log(JSON.stringify({ ...e.estimate(), next, converged }));
});
''';

void main() {
  test('중계 함수와 앱이 같은 답을 낸다', () async {
    final process = await Process.start('node', ['-e', _main]);
    final lines = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .toList();
    final errors = process.stderr.transform(utf8.decoder).join();

    final wants = <Map<String, Object>>[];
    for (var seed = 0; seed < 80; seed++) {
      final random = math.Random(seed);
      final clock = ManualClock(random.nextInt(1 << 30));
      final standard = 1790000000000000 + random.nextInt(1000000000);
      final server = SimServer(
        clock: clock,
        random: random,
        thetaUs: standard + const [0, 0, 60000, -700000][seed % 4],
        lossChance: 0,
        lagUs: seed % 7 == 0 ? 900000 : 0,
      );
      final guesses = [
        if (seed % 5 != 0) ClockGuess(offsetUs: standard + 1500, errorUs: 2000),
      ];
      final networkRtt = seed % 3 == 0 ? null : 21000 + random.nextInt(3000);
      final estimator =
          BoundaryEstimator(guesses: guesses, networkRttUs: networkRtt);
      final now = <int>[];
      final next = <int>[];
      var at = clock.us;
      for (var i = 0; i < 4 + seed % 9; i++) {
        estimator.add(await server.send(at));
        now.add(clock.us);
        at = estimator.planNextSend(clock.us, evidenceUs: 30000);
        next.add(at);
      }
      process.stdin.writeln(jsonEncode({
        'guesses': [
          for (final g in guesses)
            {'offset': g.offsetUs, 'error': g.errorUs, 'weight': g.weight},
        ],
        'networkRtt': networkRtt,
        'probes': [
          for (final p in estimator.probes)
            {'sent': p.sentUs, 'received': p.receivedUs, 'date': p.dateUs},
        ],
        'now': now,
      }));
      final e = estimator.estimate()!;
      wants.add({
        'offset': e.clockOffsetUs,
        'error': e.errorUs,
        'maxError': e.maxErrorUs,
        'bracket': e.bracketUs,
        'agreement': e.agreement,
        'samples': e.samples,
        'next': next,
        'converged': estimator.converged(targetUs: 16000, evidenceUs: 30000),
      });
    }
    unawaited(process.stdin.close());
    final got = await lines;
    expect(got, hasLength(wants.length), reason: await errors);
    for (final (i, want) in wants.indexed) {
      final answer = jsonDecode(got[i]) as Map<String, dynamic>;
      for (final MapEntry(:key, :value) in want.entries) {
        final reason = '$i번째 $key';
        if (value is List<int>) {
          for (final (j, at) in value.indexed) {
            expect((answer[key] as List)[j], closeTo(at, 1), reason: reason);
          }
        } else if (value is num) {
          // 반올림하는 방향이 달라 1µs쯤 다를 수 있습니다.
          expect(answer[key], closeTo(value, 1), reason: reason);
        } else {
          expect(answer[key], value, reason: reason);
        }
      }
    }
  }, skip: _hasNode() ? false : 'node가 없습니다');
}
