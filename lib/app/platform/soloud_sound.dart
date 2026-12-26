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
import 'audio_tap.dart';

/// 오디오 엔진의 시간축에 소리를 미리 심어 두는 출력.
///
/// "지금 재생해"라고 시키면 기기에 따라 수십 ms씩 늦지만, 엔진의 몇 번째 표본에서
/// 시작할지 미리 정해 두면 표본 단위로 정확합니다. 스피커나 블루투스 이어폰까지
/// 나가는 시간도 미리 빼서, 예약한 순간에 귀에 들리게 합니다.
class SoloudSound implements SoundOutput {
  SoloudSound({MonotonicClock? clock})
      : _clock = clock ?? MonotonicClock.instance;

  static final bool _isAndroid =
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// 엔진이 한 번에 섞는 표본 수.
  ///
  /// 안드로이드 기기는 96·192·256·480개처럼 저마다 다른 크기로 소리를 가져갑니다.
  /// 어느 크기와도 박자가 겹치지 않는 수라야 [AudioTimeline]의 추정이 치우치지
  /// 않습니다. 브라우저는 2의 거듭제곱만 받고, 화면을 그리느라 바쁜 동안 소리가
  /// 끊기지 않도록 넉넉해야 합니다.
  static final int _blockFrames = kIsWeb
      ? 2048
      : _isAndroid
          ? 487
          : 512;
  static final int _blockUs =
      _blockFrames * 1000000 ~/ BeatSynth.sampleRate;

  final MonotonicClock _clock;
  final SoLoud _engine = SoLoud.instance;
  late final AudioTap _tap = AudioTap(
    clock: _clock,
    engineUs: () => _engine.getEngineTime().inMicroseconds,
  );
  AudioTimeline _timeline = AudioTimeline(blockUs: _blockUs);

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
          bufferSize: _blockFrames,
          channels: Channels.stereo,
        );
        // 소리가 없는 동안에도 장치를 켜 두어야 첫 박이 늦지 않습니다.
        _engine.setAudioDeviceIdleTimeout(null);
        _sources = const {};
        _timeline = AudioTimeline(blockUs: _blockUs);
        _tap.attach();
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
    if (!_engine.isInitialized || _tap.offsetUs != null) return;
    final before = _clock.nowUs();
    final engine = _engine.getEngineTime().inMicroseconds;
    final reported = _engine.getHardwareOutputLatency().inMicroseconds;
    final after = _clock.nowUs();
    // 읽는 사이에 다른 일이 끼어들었으면 짝이 맞지 않습니다.
    if (after - before > 2000) return;
    final at = before + (after - before) ~/ 2;
    if (_isAndroid && reported > 0) {
      _timeline.observeQueue(at, engine, reported);
    } else {
      _timeline.observe(at, engine, _latencyOf(reported));
    }
  }

  /// 장치가 가져간 첫 소리가 들리기까지 걸리는 시간.
  ///
  /// 플랫폼이 알려 주는 값에는 장치의 버퍼에서 차례를 기다리는 시간이 빠져 있기도
  /// 합니다. 아예 알려 주지 않으면 내장 스피커의 흔한 값을 씁니다.
  int _latencyOf(int reportedUs) {
    final us = reportedUs > 0 ? reportedUs : 20000;
    if (kIsWeb) return us + _blockUs;
    return switch (defaultTargetPlatform) {
      TargetPlatform.macOS => us + _blockUs,
      TargetPlatform.windows || TargetPlatform.linux => us + _blockUs * 2,
      _ => us,
    };
  }

  int? get _offsetUs => _tap.offsetUs ?? _timeline.offsetUs;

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
    final offset = _offsetUs;
    if (offset == null) return;
    final mixed = _engine.getEngineTime().inMicroseconds;
    for (final cue in _pending) {
      final source = _sources[cue.kind];
      final engineUs = cue.atUs - offset;
      // 이미 섞은 구간이라 제때 낼 수 없는 신호는 버립니다. 늦은 박자는 없느니만
      // 못합니다.
      if (source == null || engineUs < mixed) continue;
      final handle =
          _engine.playScheduled(source, Duration(microseconds: engineUs));
      _bookings.add(_Booking(handle, cue, engineUs));
    }
  }

  @override
  void refresh() {
    if (_pending.isEmpty || !_engine.isInitialized) return;
    if (_bookings.isEmpty) return _book();
    final offset = _offsetUs;
    if (offset == null) return;
    final soon = _engine.getEngineTime().inMicroseconds + 150000;
    final rest = _bookings.where((b) => b.engineUs > soon).toList();
    if (rest.isEmpty) return;
    final next = rest.first;
    if ((next.cue.atUs - offset - next.engineUs).abs() < 3000) return;
    // 이어폰을 바꿨거나 소리가 끊겨 두 시계가 벌어졌습니다. 아직 울리지 않은 것만
    // 옮깁니다.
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
    _tap.detach();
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
