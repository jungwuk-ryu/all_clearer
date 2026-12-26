import 'dart:math' as math;

/// 오디오 엔진의 시간을 앱의 단조 시계로 옮깁니다.
///
/// 엔진의 시간은 버퍼를 하나 섞을 때마다 껑충 뛰어서, 읽은 순간에 따라 최대 버퍼
/// 하나만큼 낡은 값이 나옵니다. 여러 번 읽어 두 시계의 차이가 가장 작았던 순간, 곧
/// 버퍼가 막 섞인 직후를 기준으로 삼으면 1ms 안팎으로 맞출 수 있습니다.
class AudioTimeline {
  AudioTimeline({required this.bufferUs});

  /// 버퍼 하나의 길이. 막 섞인 버퍼는 다음 차례에 장치로 나갑니다.
  final int bufferUs;

  final List<({int atUs, int offsetUs})> _pairs = [];

  /// 단조 시각 [monotonicUs]에 읽은 엔진 시간 [engineUs]를 기록합니다.
  void observe(int monotonicUs, int engineUs) {
    final offset = monotonicUs - engineUs;
    // 장치가 멈췄다 다시 시작하면 차이가 통째로 바뀝니다.
    if (_pairs.isNotEmpty) {
      final best = _pairs.map((p) => p.offsetUs).reduce(math.min);
      if (offset < best - 30000 || offset > best + bufferUs + 60000) {
        _pairs.clear();
      }
    }
    _pairs.add((atUs: monotonicUs, offsetUs: offset));
    _pairs.removeWhere((p) => p.atUs < monotonicUs - 4000000);
  }

  bool get isReady => _pairs.length >= 8;

  int get _offsetUs => _pairs.map((p) => p.offsetUs).reduce(math.min);

  /// 단조 시각 [monotonicUs]에 귀에 들리려면 엔진 시간 몇에 재생해야 하는지.
  int engineTimeFor(int monotonicUs, {required int latencyUs}) =>
      monotonicUs - latencyUs - bufferUs - _offsetUs;
}
