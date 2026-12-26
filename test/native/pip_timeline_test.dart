@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:allclearer/app/core/cue/cue_plan.dart';
import 'package:allclearer/app/core/timing/countdown_text.dart';
import 'package:allclearer/app/core/timing/kst.dart';
import 'package:flutter_test/flutter_test.dart';

/// iOS의 작은 창은 Swift로 직접 그립니다. 앱과 한 박자로 보이려면 두 쪽의 계산이
/// 똑같아야 하므로, Swift 코드를 실제로 컴파일해 값을 맞춰 봅니다.
///
/// `swiftc`가 없는 컴퓨터에서는 건너뜁니다. 다른 곳에 두었다면 `SWIFTC`로 알려 주세요.
String? _swiftc() {
  final given = Platform.environment['SWIFTC'];
  if (given != null && File(given).existsSync()) return given;
  try {
    final found = Process.runSync('which', ['swiftc']);
    final path = (found.stdout as String).trim();
    return found.exitCode == 0 && path.isNotEmpty ? path : null;
  } on ProcessException {
    return null;
  }
}

const _main = '''
import Foundation

@main
struct Check {
  static func main() {
    while let line = readLine() {
      let v = line.split(separator: " ").compactMap { Int64(\$0) }
      let label = PipTimeline.label(left: v[0], beat: v[1], now: v[2])
      let offset = -v[1]
      print(
        label.text, label.width, label.weight, PipTimeline.ballHeight(offset),
        PipTimeline.beatPulse(offset), PipTimeline.energy(beat: v[1]),
        PipTimeline.flood(offset, flash: true),
        PipTimeline.flood(offset, flash: false), separator: "|")
    }
  }
}
''';

void main() {
  final swiftc = _swiftc();

  test('Swift와 Dart의 카운트다운이 똑같다', () async {
    final dir = Directory.systemTemp.createTempSync('pip_timeline');
    addTearDown(() => dir.deleteSync(recursive: true));
    final main = File('${dir.path}/Check.swift')..writeAsStringSync(_main);
    final built = Process.runSync(swiftc!, [
      '-parse-as-library',
      '-o',
      '${dir.path}/check',
      'ios/Runner/PipTimeline.swift',
      main.path,
    ]);
    expect(built.exitCode, 0, reason: '${built.stderr}');

    final open = kst(2027, 1, 8, 20).epochUs;
    final lefts = <int>{
      for (var t = -3000000; t <= 13000000; t += 7919) t,
      for (var t = -90000000; t <= 90000000; t += 333331) t,
      for (var t = 0; t <= 100000; t += 1373) t * 1000000,
      // 경계에서 하나씩 앞뒤로.
      for (final edge in [
        0, 500000, 1000000, 2500000, 3000000, 10000000, 60000000, //
        3600000000, 86400000000, 432000000000,
      ])
        for (final d in [-1, 0, 1]) edge + d,
    };
    final rows = [
      for (final left in lefts) (left: left, beat: left - 17000, now: open - left),
    ];

    final process = await Process.start('${dir.path}/check', const []);
    for (final row in rows) {
      process.stdin.writeln('${row.left} ${row.beat} ${row.now}');
    }
    unawaited(process.stdin.close());
    final lines = await process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .toList();
    expect(lines, hasLength(rows.length));

    for (final (i, row) in rows.indexed) {
      final got = lines[i].split('|');
      final want = countdownText(row.left, row.beat, nowUs: row.now);
      final reason = 'left=${row.left} beat=${row.beat}';
      expect(got[0], want.text, reason: reason);
      expect(double.parse(got[1]), closeTo(want.width, 1e-9), reason: reason);
      expect(double.parse(got[2]), want.weight, reason: reason);
      expect(double.parse(got[3]), closeTo(ballHeight(-row.beat), 1e-9),
          reason: reason);
      expect(double.parse(got[4]), closeTo(beatPulse(-row.beat), 1e-9),
          reason: reason);
      expect(double.parse(got[5]), closeTo(horizonEnergy(row.beat), 1e-9),
          reason: reason);
      expect(double.parse(got[6]), closeTo(floodAt(-row.beat, flash: true), 1e-9),
          reason: reason);
      expect(double.parse(got[7]), closeTo(floodAt(-row.beat, flash: false), 1e-9),
          reason: reason);
    }
  }, skip: swiftc == null ? 'swiftc가 없습니다' : false);
}
