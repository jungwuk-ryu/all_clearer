import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../core/time/monotonic_clock.dart';
import 'audio_tap.dart';

AudioTap createAudioTap(MonotonicClock clock, int Function() engineUs) =>
    _WebTap(clock, engineUs);

/// 오디오 엔진(miniaudio)이 켠 장치의 목록.
@JS('miniaudio')
external _Miniaudio? get _miniaudio;

extension type _Miniaudio(JSObject _) implements JSObject {
  external JSArray<_Device?>? get devices;
}

extension type _Device(JSObject _) implements JSObject {
  external web.AudioContext? get webaudio;
  external web.ScriptProcessorNode? get scriptNode;
}

class _WebTap implements AudioTap {
  _WebTap(this._clock, this._engineUs);

  final MonotonicClock _clock;
  final int Function() _engineUs;

  web.AudioContext? _context;
  web.ScriptProcessorNode? _node;

  /// 오디오 시계 − 엔진 시간. 묶음마다 정확히 알 수 있습니다.
  double? _engineToContext;

  /// 단조 시각 − 오디오 시계. 장치가 알려 주는 값이라 몇 ms씩 흔들립니다.
  final List<double> _contextToClock = [];

  static const _keep = 48;
  static const _enough = 4;

  @override
  int? get offsetUs {
    final engine = _engineToContext;
    if (engine == null || _contextToClock.length < _enough) return null;
    final sorted = [..._contextToClock]..sort();
    return (engine + sorted[sorted.length ~/ 2]).round();
  }

  @override
  void attach() {
    detach();
    for (final device in _miniaudio?.devices?.toDart ?? const <_Device?>[]) {
      final node = device?.scriptNode;
      final context = device?.webaudio;
      if (node == null || context == null) continue;
      _node = node;
      _context = context;
      // 엔진이 먼저 걸어 둔 처리기가 묶음을 다 섞은 다음에 불립니다.
      node.addEventListener('audioprocess', _listener);
      return;
    }
  }

  @override
  void detach() {
    _node?.removeEventListener('audioprocess', _listener);
    _node = null;
    _context = null;
    _engineToContext = null;
    _contextToClock.clear();
  }

  late final JSFunction _listener = _onBlock.toJS;

  void _onBlock(web.AudioProcessingEvent event) {
    final context = _context;
    if (context == null) return;
    // 엔진은 이 묶음을 내주자마자 다음 묶음을 섞었으므로, 엔진 시간은 이 묶음의
    // 시작보다 두 묶음 앞서 있습니다.
    final startUs = _engineUs() - event.outputBuffer.duration * 2e6;
    _engineToContext = event.playbackTime * 1e6 - startUs;

    final stamp = context.getOutputTimestamp();
    final heard = stamp.contextTime;
    final at = stamp.performanceTime;
    final now = web.window.performance.now();
    // 장치가 막 켜져서 아직 아무 소리도 나가지 않았으면 0입니다.
    if (heard <= 0 || at <= 0 || (now - at).abs() > 1000) return;
    _contextToClock.add(_clock.nowUs() + (at - now) * 1000 - heard * 1e6);
    if (_contextToClock.length > _keep) _contextToClock.removeAt(0);
  }
}
