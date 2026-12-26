import 'dart:math' as math;

/// 신호의 종류. 소리·진동·화면이 같은 이름을 씁니다.
enum CueKind {
  /// 10~6초 전의 가벼운 박.
  tick,

  /// 5~1초 전의 큰 박.
  beat,

  /// 마지막 3초의 반 박. 사람은 0.5초 간격일 때 박자를 가장 정확히 탑니다.
  half,

  /// 누르는 순간.
  go,
}

class Cue {
  const Cue(this.offsetUs, this.kind);

  /// 마지막 신호를 0으로 한 상대 시각.
  final int offsetUs;
  final CueKind kind;
}

/// 마지막 10초의 악보.
///
/// 처음에는 1초에 한 번씩 가볍게 세다가 5초부터 또렷해지고, 마지막 3초에는 반 박이
/// 끼어들어 자연스럽게 "하나-둘-셋-지금"의 리듬이 됩니다.
const cueSheet = <Cue>[
  Cue(-10000000, CueKind.tick),
  Cue(-9000000, CueKind.tick),
  Cue(-8000000, CueKind.tick),
  Cue(-7000000, CueKind.tick),
  Cue(-6000000, CueKind.tick),
  Cue(-5000000, CueKind.beat),
  Cue(-4000000, CueKind.beat),
  Cue(-3000000, CueKind.beat),
  Cue(-2500000, CueKind.half),
  Cue(-2000000, CueKind.beat),
  Cue(-1500000, CueKind.half),
  Cue(-1000000, CueKind.beat),
  Cue(-500000, CueKind.half),
  Cue(0, CueKind.go),
];

/// 공이 선에 닿는 순간들. 화면의 공은 이 박자 사이를 포물선으로 오갑니다.
///
/// [offsetUs](마지막 신호 기준)일 때 공의 높이를 0(선)~1(꼭대기)로 돌려줍니다.
double ballHeight(int offsetUs) {
  if (offsetUs >= 0) return 0;
  final half = offsetUs > -3000000;
  final period = half ? 500000 : 1000000;
  final phase = (offsetUs % period) / period;
  // 반 박에서는 낮게, 온 박에서는 높게 튑니다.
  final peak = half ? .62 : 1.0;
  return 4 * phase * (1 - phase) * peak;
}

/// 박자가 울린 직후에 1이었다가 빠르게 잦아드는 값. 숫자와 선이 이 값으로 두근거립니다.
double beatPulse(int offsetUs) {
  if (offsetUs < cueSheet.first.offsetUs) return 0;
  Cue? last;
  for (final cue in cueSheet) {
    if (cue.offsetUs > offsetUs) break;
    last = cue;
  }
  final strength = switch (last!.kind) {
    CueKind.tick => .5,
    CueKind.beat => 1.0,
    CueKind.half => .42,
    CueKind.go => 1.0,
  };
  return strength * math.exp(-(offsetUs - last.offsetUs) / 110000);
}

/// 지평선의 밝기. 신호 한 시간 전에는 어스름하고, 직전에는 환합니다.
///
/// 3600초 전을 0, 0초 전을 1로 잇는 로그 눈금이라 마지막으로 갈수록 빨리 밝아집니다.
double horizonEnergy(int beatLeftUs) {
  final left = beatLeftUs / 1e6;
  if (left <= 0) return 1;
  final t = 1 - math.log(left + 1) / math.log(3600);
  return .10 + .84 * t.clamp(0.0, 1.0);
}

/// 열린 뒤 빛이 차오르는 정도. [offsetUs]는 신호가 울린 뒤 지난 시간입니다.
double floodAt(int offsetUs, {required bool flash}) {
  if (offsetUs < 0) return 0;
  final t = offsetUs / 1e6;
  // 신호와 동시에 밝아져야 하므로 차오르는 시간은 아주 짧게 둡니다.
  final up = (t / .09).clamp(0.0, 1.0);
  final down = ((t - 1.7) / .9).clamp(0.0, 1.0);
  return (flash ? 1.0 : .42) * up * (1 - down * down * (3 - 2 * down));
}

/// 음성 안내 시점.
const voiceMarks = <({int offsetUs, String text})>[
  (offsetUs: -300000000, text: '5분 남았어요'),
  (offsetUs: -60000000, text: '1분 남았어요'),
  (offsetUs: -30000000, text: '30초 남았어요'),
  (offsetUs: -11600000, text: '준비하세요'),
];
