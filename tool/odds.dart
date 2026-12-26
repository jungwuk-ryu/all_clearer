// 같은 사람이 눌러도 방법에 따라 서버에 닿는 순간이 얼마나 달라지는지 계산합니다.
//
//   dart run tool/odds.dart
//
// 실제 예매 기록이 아니라, 아래에 적은 가정으로 한 번에 40만 판씩 돌려 본 결과입니다.
import 'dart:io';
import 'dart:math' as math;

import 'package:allclearer/app/core/timing/golden_timing.dart';
import 'package:allclearer/app/core/timing/tap_profile.dart';

/// 서버까지 가는 시간과 그 흔들림(ms). 국내 와이파이에서 흔한 값.
const oneWay = 12.0;
const jitter = 3.0;

/// 오픈보다 먼저 닿으면 다시 눌러야 해서 잃는 시간(ms). 새로고침해야 열리는 곳 기준.
const early = 450.0;

/// 숫자가 바뀐 것을 보고 누르기까지(ms). 단순 반응 시간과 손가락을 떼는 시간.
const reaction = 250.0;
const lift = 80.0;

/// 박자에 맞춰 누를 때의 버릇(ms). 조금 일찍 닿고, 떼는 순간은 조금 늦습니다.
const habit = 46.0;

final _random = math.Random(20270105);

double _normal() =>
    math.sqrt(-2 * math.log(1 - _random.nextDouble())) *
    math.cos(2 * math.pi * _random.nextDouble());

void _play(String name, double Function() arrive) {
  const rounds = 400000;
  var tooEarly = 0;
  final delays = List.generate(rounds, (_) {
    final at = arrive();
    if (at >= 0) return at;
    tooEarly++;
    return math.max(0.0, at + early);
  })
    ..sort();
  String at(double q) => delays[(q * (rounds - 1)).round()].round().toString();
  final risk = (tooEarly / rounds * 100).toStringAsFixed(1);
  stdout.writeln('| $name | ${at(.5)}ms | ${at(.9)}ms | $risk% |');
}

void main() {
  stdout.writeln('| 방법 | 절반은 이 안에 | 열에 아홉은 이 안에 | 너무 이를 확률 |');
  stdout.writeln('| --- | ---: | ---: | ---: |');

  // `Date`는 1초 단위라, 한 번만 읽으면 진짜 시각은 그 뒤 0~1초 사이 어디든 됩니다.
  double coarse() => _random.nextDouble() * 1000;
  double react() => reaction + lift + _normal() * 40;
  double beat(double sigma) => habit + _normal() * sigma;
  double travel() => oneWay + _normal() * jitter;

  _play('서버 시각을 초 단위로 읽는 시계를 보고 누르기',
      () => coarse() + react() + travel());
  _play('정확한 시계를 보고 누르기', () => react() + travel());
  _play('정확한 시계의 박자에 맞춰 누르기', () => beat(42) + travel());

  for (final (name, sigma) in [('연습 전', 42.0), ('연습 뒤', 19.0)]) {
    final golden = GoldenTiming.compute(
      style: OpenStyle.reload,
      oneWayUs: (oneWay * 1000).round(),
      jitterUs: (jitter * 1000).round(),
      clockErrorUs: 3400,
      profile: TapProfile(
        downBiasUs: -31000,
        upBiasUs: (habit * 1000).round(),
        sigmaUs: (sigma * 1000).round(),
        samples: 24,
        updatedAtUs: 0,
      ),
    );
    _play('올클러의 골든 타이밍, $name',
        () => golden.beatUs / 1000 + beat(sigma) + travel() + _normal() * 1.9);
  }
}
