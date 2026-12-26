import 'dart:math' as math;
import 'dart:typed_data';

import '../../data/settings.dart';
import 'cue_plan.dart';

/// 신호음을 직접 만들어 냅니다.
///
/// 녹음된 파일은 앞에 몇 ms의 여백이 있기 마련이라 정확한 순간에 재생해도 늦게
/// 들립니다. 여기서 만든 소리는 첫 표본부터 바로 터지므로, 예약한 시각이 곧 들리는
/// 시각이 됩니다.
abstract final class BeatSynth {
  static const sampleRate = 48000;

  /// 16비트 모노 WAV.
  static Uint8List wav(SoundTheme theme, CueKind kind) =>
      _encode(render(theme, kind));

  static Float64List render(SoundTheme theme, CueKind kind) {
    final voice = switch (theme) {
      SoundTheme.wood => _wood(kind),
      SoundTheme.digital => _digital(kind),
      SoundTheme.bell => _bell(kind),
    };
    final gain = switch (kind) {
      CueKind.tick => .42,
      CueKind.half => .30,
      CueKind.beat => .82,
      CueKind.go => .96,
    };
    final peak = voice.fold(0.0, (m, v) => math.max(m, v.abs()));
    for (var i = 0; i < voice.length; i++) {
      voice[i] = voice[i] / peak * gain;
    }
    // 끝이 뚝 끊기며 나는 잡음을 막습니다.
    final fade = math.min(voice.length, sampleRate ~/ 100);
    for (var i = 0; i < fade; i++) {
      voice[voice.length - 1 - i] *= i / fade;
    }
    return voice;
  }

  static Float64List _wood(CueKind kind) {
    if (kind == CueKind.go) {
      // 마림바 두 음. 앞의 박들과 확실히 다르게 들립니다.
      return _mix(.62, [
        for (final f in [1046.5, 1568.0]) ...[
          _Partial(f, 1, .16),
          _Partial(f * 3.93, .28, .035),
        ],
        const _Partial(2093, .35, .10),
      ], click: .5);
    }
    final f = switch (kind) {
      CueKind.tick => 920.0,
      CueKind.half => 1240.0,
      _ => 1080.0,
    };
    return _mix(kind == CueKind.beat ? .12 : .07, [
      _Partial(f, 1, .018),
      _Partial(f * 2.71, .45, .009),
      _Partial(f * .52, .5, .026),
    ], click: .7);
  }

  static Float64List _digital(CueKind kind) {
    final (f, length) = switch (kind) {
      CueKind.tick => (880.0, .045),
      CueKind.half => (1320.0, .035),
      CueKind.beat => (988.0, .075),
      CueKind.go => (1976.0, .52),
    };
    final n = (length * sampleRate).round();
    final out = Float64List(n);
    for (var i = 0; i < n; i++) {
      final t = i / sampleRate;
      var v = 0.0;
      // 각진 파형을 홀수 배음 네 개로 만들어 거슬리는 고음을 뺍니다.
      for (var h = 1; h <= 7; h += 2) {
        if (f * h > 16000) break;
        v += math.sin(2 * math.pi * f * h * t + math.pi / 2 * (h == 1 ? 1 : 0)) /
            (h * h);
      }
      final sustain = kind == CueKind.go ? math.exp(-t * 2.2) : 1.0;
      out[i] = v * sustain;
    }
    return out;
  }

  static Float64List _bell(CueKind kind) {
    final (f, length, decay) = switch (kind) {
      CueKind.tick => (1318.5, .30, .07),
      CueKind.half => (1760.0, .22, .05),
      CueKind.beat => (1568.0, .48, .12),
      CueKind.go => (2093.0, 1.30, .42),
    };
    return _mix(length, [
      _Partial(f, 1, decay),
      _Partial(f * 2.0, .5, decay * .55),
      _Partial(f * 2.76, .34, decay * .35),
      _Partial(f * 5.4, .16, decay * .14),
      if (kind == CueKind.go) _Partial(f * .5, .5, decay * 1.1),
    ], click: .22);
  }

  /// 감쇠하는 배음을 겹치고, 맨 앞에 아주 짧은 '탁' 소리를 얹습니다.
  static Float64List _mix(
    double seconds,
    List<_Partial> partials, {
    required double click,
  }) {
    final n = (seconds * sampleRate).round();
    final out = Float64List(n);
    for (final p in partials) {
      final step = 2 * math.pi * p.frequency / sampleRate;
      final fall = math.exp(-1 / (p.decay * sampleRate));
      var gain = p.gain;
      for (var i = 0; i < n; i++) {
        out[i] += math.cos(step * i) * gain;
        gain *= fall;
      }
    }
    final noise = math.Random(7);
    final length = (sampleRate * .0022).round();
    for (var i = 0; i < length && i < n; i++) {
      out[i] += (noise.nextDouble() * 2 - 1) * click * (1 - i / length);
    }
    return out;
  }

  static Uint8List _encode(Float64List samples) {
    final bytes = ByteData(44 + samples.length * 2);
    void ascii(int at, String text) {
      for (var i = 0; i < text.length; i++) {
        bytes.setUint8(at + i, text.codeUnitAt(i));
      }
    }

    ascii(0, 'RIFF');
    bytes.setUint32(4, 36 + samples.length * 2, Endian.little);
    ascii(8, 'WAVEfmt ');
    bytes
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, sampleRate, Endian.little)
      ..setUint32(28, sampleRate * 2, Endian.little)
      ..setUint16(32, 2, Endian.little)
      ..setUint16(34, 16, Endian.little);
    ascii(36, 'data');
    bytes.setUint32(40, samples.length * 2, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      bytes.setInt16(44 + i * 2,
          (samples[i].clamp(-1.0, 1.0) * 32767).round(), Endian.little);
    }
    return bytes.buffer.asUint8List();
  }
}

class _Partial {
  const _Partial(this.frequency, this.gain, this.decay);

  final double frequency;
  final double gain;

  /// 소리가 1/e로 줄어드는 시간(초).
  final double decay;
}
