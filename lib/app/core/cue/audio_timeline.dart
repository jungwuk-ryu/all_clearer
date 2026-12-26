import 'dart:math' as math;

/// 엔진 시간을 귀에 들리는 시각으로 옮깁니다.
///
/// 엔진 시간 `E`에 놓은 소리는 단조 시각 `E + offsetUs`에 들립니다. 이 차이를 알면
/// 소리를 "몇 시 몇 분에 들리게" 예약할 수 있습니다.
///
/// 엔진은 소리를 [blockUs] 길이의 묶음으로 섞고, 한 묶음을 다 넘기는 즉시 다음 묶음을
/// 미리 섞어 둡니다. 그래서 엔진의 시간은 묶음만큼씩 껑충 뛰고, 장치에 실제로 넘긴
/// 소리보다 0에서 한 묶음까지 앞서 갑니다. 얼마나 앞섰는지는 알려 주지 않으므로 여러
/// 번 읽어서 가려냅니다.
class AudioTimeline {
  AudioTimeline({required this.blockUs});

  /// 엔진이 한 번에 섞는 길이.
  final int blockUs;

  static const _windowUs = 3000000;
  static const _recentUs = 700000;

  /// 이보다 많이 벌어지면 장치가 소리를 건너뛰었거나 다시 켜진 것으로 봅니다.
  static const _jumpUs = 5000;

  static const _enough = 8;

  final _heard = <_Reading>[];
  final _mixed = <_Reading>[];
  final _steps = <_Reading>[];
  int? _lastEngineUs;
  int _latencyUs = 0;

  /// [atUs]에 읽은 엔진 시간이 [engineUs]이고, 장치에 넘긴 소리가 모두 나가기까지
  /// [remainingUs]가 남아 있을 때. (안드로이드)
  ///
  /// 엔진이 앞서 간 만큼은 0에서 한 묶음 사이를 고르게 오가므로 가운데를 씁니다.
  void observeQueue(int atUs, int engineUs, int remainingUs) =>
      _add(_heard, atUs, atUs + remainingUs - engineUs + blockUs ~/ 2);

  /// [atUs]에 읽은 엔진 시간이 [engineUs]이고, 장치가 가져간 첫 소리가 [latencyUs] 뒤에
  /// 들린다는 것만 알 때. (iOS와 데스크톱)
  ///
  /// 두 시계의 차이가 가장 작았던 순간이 엔진이 가장 앞서 간 때, 곧 꼭 한 묶음을 앞서
  /// 간 때입니다.
  void observe(int atUs, int engineUs, int latencyUs) {
    _latencyUs = latencyUs;
    final step = engineUs - (_lastEngineUs ?? engineUs);
    _lastEngineUs = engineUs;
    if (step > 0) _add(_steps, atUs, step);
    _add(_mixed, atUs, atUs - engineUs);
  }

  /// 아직 모르면 null.
  int? get offsetUs {
    if (_heard.length >= _enough) return _settled(_heard, _median);
    if (_mixed.length < _enough) return null;
    return _settled(_mixed, _lowest) + blockUs + _callbackUs + _latencyUs;
  }

  /// 장치가 한 번에 가져가는 길이. 부탁한 것보다 크면 엔진의 시간이 그만큼씩 뜁니다.
  int get _callbackUs => _steps.length < 4
      ? blockUs
      : math.max(blockUs, _lowest(_steps));

  static void _add(List<_Reading> list, int atUs, int us) {
    list.add((atUs: atUs, us: us));
    list.removeWhere((r) => r.atUs < atUs - _windowUs);
  }

  /// 최근 값이 한꺼번에 달라졌으면 예전 것을 버리고 최근 것만 봅니다.
  static int _settled(List<_Reading> list, int Function(List<_Reading>) pick) {
    final all = pick(list);
    final since = list.last.atUs - _recentUs;
    final recent = [
      for (final r in list)
        if (r.atUs >= since) r,
    ];
    if (recent.length < _enough || recent.length == list.length) return all;
    final now = pick(recent);
    if ((now - all).abs() < _jumpUs) return all;
    list
      ..clear()
      ..addAll(recent);
    return now;
  }

  static int _lowest(List<_Reading> list) =>
      list.map((r) => r.us).reduce(math.min);

  static int _median(List<_Reading> list) {
    final sorted = [for (final r in list) r.us]..sort();
    return sorted[sorted.length ~/ 2];
  }
}

typedef _Reading = ({int atUs, int us});
