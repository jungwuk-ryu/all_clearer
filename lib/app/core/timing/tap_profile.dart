import 'dart:math' as math;

/// 박자에 맞춰 누른 기록 한 번. 박자보다 빠르면 음수입니다.
class TapSample {
  const TapSample({required this.downUs, required this.upUs});

  /// 손가락이 화면에 닿은 순간.
  final int downUs;

  /// 손가락을 뗀 순간. 웹과 앱의 버튼은 대부분 이때 눌린 것으로 처리됩니다.
  final int upUs;
}

/// 사람마다 다른 "손끝의 버릇".
///
/// 박자에 맞춰 두드리면 누구나 조금씩 일찍 두드리고(평균 20~50ms), 손가락을 떼는
/// 데까지 또 시간이 걸립니다. 버릇은 사람마다 다르지만 한 사람 안에서는 일정해서,
/// 재 두면 그만큼 신호를 옮겨 상쇄할 수 있습니다.
class TapProfile {
  const TapProfile({
    required this.downBiasUs,
    required this.upBiasUs,
    required this.sigmaUs,
    required this.samples,
    required this.updatedAtUs,
  });

  final int downBiasUs;
  final int upBiasUs;

  /// 누를 때마다 흔들리는 정도(표준편차).
  final int sigmaUs;

  /// 지금까지 반영한 탭 수.
  final int samples;
  final int updatedAtUs;

  /// 보정을 믿을 만한 최소 탭 수.
  static const minSamples = 6;

  /// 탭 기록에서 버릇을 뽑아냅니다. 쓸 만한 기록이 모자라면 null.
  static TapProfile? fromTaps(List<TapSample> taps, {required int atUs}) {
    // 박자를 놓친 탭은 버릇이 아니라 실수입니다.
    final valid = taps
        .where((t) => t.downUs.abs() < 250000 && t.upUs - t.downUs < 400000)
        .toList();
    if (valid.length < minSamples) return null;
    final up = _center([for (final t in valid) t.upUs]);
    final down = _center([for (final t in valid) t.downUs]);
    return TapProfile(
      downBiasUs: down.center,
      upBiasUs: up.center,
      sigmaUs: up.sigma.clamp(8000, 120000),
      samples: valid.length,
      updatedAtUs: atUs,
    );
  }

  /// 새 기록을 더합니다. 최근 기록일수록 무겁게 반영합니다.
  TapProfile merge(TapProfile newer) {
    final old = math.min(samples, 24).toDouble();
    final fresh = newer.samples * 1.5;
    int mix(int a, int b) => ((a * old + b * fresh) / (old + fresh)).round();
    return TapProfile(
      downBiasUs: mix(downBiasUs, newer.downBiasUs),
      upBiasUs: mix(upBiasUs, newer.upBiasUs),
      sigmaUs: mix(sigmaUs, newer.sigmaUs),
      samples: samples + newer.samples,
      updatedAtUs: newer.updatedAtUs,
    );
  }

  Map<String, dynamic> toJson() => {
        'down': downBiasUs,
        'up': upBiasUs,
        'sigma': sigmaUs,
        'samples': samples,
        'at': updatedAtUs,
      };

  static TapProfile? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    int? read(String key) => (json[key] as num?)?.toInt();
    final down = read('down'), up = read('up'), sigma = read('sigma');
    if (down == null || up == null || sigma == null) return null;
    return TapProfile(
      downBiasUs: down,
      upBiasUs: up,
      sigmaUs: sigma,
      samples: read('samples') ?? minSamples,
      updatedAtUs: read('at') ?? 0,
    );
  }
}

/// 튀는 값에 흔들리지 않는 중심과 퍼짐.
({int center, int sigma}) _center(List<int> values) {
  final median = medianOf(values);
  final mad = medianOf([for (final v in values) (v - median).abs()]);
  final spread = math.max(8000, (mad * 1.4826).round());
  final kept = values.where((v) => (v - median).abs() <= spread * 3).toList();
  final mean = kept.reduce((a, b) => a + b) / kept.length;
  final variance = kept.length < 2
      ? 0.0
      : kept.map((v) => (v - mean) * (v - mean)).reduce((a, b) => a + b) /
          (kept.length - 1);
  return (center: mean.round(), sigma: math.sqrt(variance).round());
}

int medianOf(List<int> values) {
  final sorted = [...values]..sort();
  final n = sorted.length;
  return n.isOdd ? sorted[n ~/ 2] : (sorted[n ~/ 2 - 1] + sorted[n ~/ 2]) ~/ 2;
}
