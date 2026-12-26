import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import '../core/cue/audio_timeline.dart';
import '../core/cue/beat_synth.dart';
import '../core/cue/cue_plan.dart';
import '../core/cue/outputs.dart';
import '../core/time/monotonic_clock.dart';
import '../data/settings.dart';

/// 오디오 엔진의 시간축에 소리를 미리 심어 두는 출력.
///
/// "지금 재생해"라고 시키면 기기에 따라 수십 ms씩 늦지만, 엔진의 몇 번째 표본에서
/// 시작할지 미리 정해 두면 표본 단위로 정확합니다. 스피커나 블루투스 이어폰까지
/// 나가는 시간도 미리 빼서, 예약한 순간에 귀에 들리게 합니다.
class SoloudSound implements SoundOutput {
  SoloudSound({MonotonicClock? clock})
      : _clock = clock ?? MonotonicClock.instance;

  static const _bufferFrames = 1024;
  static const _bufferUs = _bufferFrames * 1000000 ~/ BeatSynth.sampleRate;

  final MonotonicClock _clock;
  final SoLoud _engine = SoLoud.instance;
  final AudioTimeline _timeline = AudioTimeline(bufferUs: _bufferUs);

  Map<CueKind, AudioSource> _sources = const {};
  SoundTheme? _theme;

  /// 켜거나 끄는 중인 일. 엔진을 끄는 도중에 다시 켜면 엉키므로 하나씩 합니다.
  Future<void>? _busy;
  Timer? _observer;
  List<TimedCue> _pending = const [];
  final List<_Booking> _bookings = [];

  @override
  Future<bool> prepare(SoundTheme theme) async {
    await _idle();
    if (_theme == theme && _engine.isInitialized) return true;
    final job = _prepare(theme);
    _busy = job;
    try {
      return await job;
    } finally {
      _busy = null;
    }
  }

  Future<void> _idle() async {
    while (_busy != null) {
      await _busy;
    }
  }

  Future<bool> _prepare(SoundTheme theme) async {
    try {
      if (!_engine.isInitialized) {
        await _configureSession();
        await _engine.init(
          sampleRate: BeatSynth.sampleRate,
          bufferSize: _bufferFrames,
          channels: Channels.stereo,
        );
        // 소리가 없는 동안에도 장치를 켜 두어야 첫 박이 늦지 않습니다.
        _engine.setAudioDeviceIdleTimeout(null);
        _sources = const {};
      }
      final old = _sources.values.toList();
      final fresh = <CueKind, AudioSource>{};
      for (final kind in CueKind.values) {
        fresh[kind] = await _engine.loadMem(
          'cue-${theme.name}-${kind.name}.wav',
          BeatSynth.wav(theme, kind),
        );
      }
      _sources = fresh;
      _theme = theme;
      for (final source in old) {
        unawaited(_engine.disposeSource(source));
      }
      await _observeFor(const Duration(milliseconds: 260));
      return true;
    } catch (error) {
      debugPrint('sound: $error');
      return false;
    }
  }

  Future<void> _configureSession() async {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.linux) return;
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration(
      // 무음 스위치가 켜져 있어도 들리고, 듣고 있던 음악은 끊지 않습니다.
      avAudioSessionCategory: AVAudioSessionCategory.playback,
      avAudioSessionCategoryOptions:
          AVAudioSessionCategoryOptions.mixWithOthers,
      androidAudioAttributes: AndroidAudioAttributes(
        contentType: AndroidAudioContentType.sonification,
        usage: AndroidAudioUsage.media,
      ),
      androidWillPauseWhenDucked: false,
    ));
    // 안드로이드에서 활성화하면 다른 앱의 음악이 멈추므로 iOS에서만 합니다.
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      await session.setActive(true);
    }
  }

  Future<void> _observeFor(Duration duration) async {
    final end = _clock.nowUs() + duration.inMicroseconds;
    while (_clock.nowUs() < end) {
      _observe();
      await Future<void>.delayed(const Duration(milliseconds: 3));
    }
  }

  void _observe() {
    if (!_engine.isInitialized) return;
    final before = _clock.nowUs();
    final engine = _engine.getEngineTime().inMicroseconds;
    final after = _clock.nowUs();
    if (after - before < 2000) {
      _timeline.observe(before + (after - before) ~/ 2, engine);
    }
  }

  @override
  int? get outputLatencyUs {
    if (!_engine.isInitialized) return null;
    final us = _engine.getHardwareOutputLatency().inMicroseconds;
    return us <= 0 ? null : us;
  }

  /// 지연을 아직 모르면 내장 스피커의 흔한 값을 씁니다.
  int get _latencyUs => outputLatencyUs ?? 20000;

  @override
  void schedule(List<TimedCue> cues) {
    _cancelBookings();
    _pending = cues;
    if (!_engine.isInitialized || _sources.isEmpty) return;
    _observer ??=
        Timer.periodic(const Duration(milliseconds: 9), (_) => _observe());
    _observe();
    _book();
  }

  void _book() {
    if (!_timeline.isReady) return;
    final now = _clock.nowUs();
    final latency = _latencyUs;
    for (final cue in _pending) {
      if (cue.atUs < now + latency + 10000) continue;
      final source = _sources[cue.kind];
      if (source == null) continue;
      final engineUs = _timeline.engineTimeFor(cue.atUs, latencyUs: latency);
      final handle =
          _engine.playScheduled(source, Duration(microseconds: engineUs));
      _bookings.add(_Booking(handle, cue, engineUs));
    }
  }

  @override
  void refresh() {
    if (_pending.isEmpty || !_engine.isInitialized) return;
    if (_bookings.isEmpty) {
      _book();
      return;
    }
    final latency = _latencyUs;
    final soon = _clock.nowUs() + latency + 200000;
    final rest = _bookings.where((b) => b.cue.atUs > soon).toList();
    if (rest.isEmpty) return;
    final next = rest.first;
    final ideal = _timeline.engineTimeFor(next.cue.atUs, latencyUs: latency);
    if ((ideal - next.engineUs).abs() < 3000) return;
    // 이어폰을 바꿨거나 두 시계가 벌어졌습니다. 아직 울리지 않은 것만 옮깁니다.
    for (final booking in rest) {
      unawaited(_engine.stop(booking.handle));
      _bookings.remove(booking);
    }
    _pending = [for (final b in rest) b.cue];
    _book();
  }

  void _cancelBookings() {
    if (_engine.isInitialized) {
      for (final booking in _bookings) {
        unawaited(_engine.stop(booking.handle));
      }
    }
    _bookings.clear();
  }

  @override
  void cancel() {
    _cancelBookings();
    _pending = const [];
    _observer?.cancel();
    _observer = null;
  }

  @override
  void play(CueKind kind) {
    final source = _sources[kind];
    if (source != null && _engine.isInitialized) _engine.play(source);
  }

  @override
  Future<void> release() async {
    await _idle();
    cancel();
    _sources = const {};
    _theme = null;
    if (!_engine.isInitialized) return;
    final job = _busy = _shutDown();
    try {
      await job;
    } finally {
      _busy = null;
    }
  }

  Future<void> _shutDown() async {
    await _engine.deinitAsync();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      // 켜 둔 채로 두면 다른 앱의 소리 설정에 영향을 줍니다.
      await (await AudioSession.instance).setActive(false);
    }
  }
}

class _Booking {
  const _Booking(this.handle, this.cue, this.engineUs);

  final SoundHandle handle;
  final TimedCue cue;
  final int engineUs;
}
