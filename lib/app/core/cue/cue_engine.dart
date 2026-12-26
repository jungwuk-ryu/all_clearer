import 'dart:async';

import '../../data/settings.dart';
import '../time/monotonic_clock.dart';
import 'cue_plan.dart';
import 'outputs.dart';

/// 소리·진동·음성을 한 순간에 맞춰 울립니다.
///
/// 신호가 필요한 순간에 울리라고 시키면 이미 늦습니다. 그래서 마지막 12초에 들어서면
/// 남은 신호를 통째로 예약해 두고, 시계가 다시 맞춰지거나 이어폰이 바뀌면 고쳐서
/// 다시 예약합니다.
class CueEngine {
  CueEngine({
    required this.sound,
    required this.haptics,
    required this.voice,
    MonotonicClock? clock,
  }) : _clock = clock ?? MonotonicClock.instance;

  final SoundOutput sound;
  final HapticOutput haptics;
  final VoiceOutput voice;
  final MonotonicClock _clock;

  static const _leadUs = 12000000;

  /// 이보다 가까운 신호는 제때 전달된다고 장담할 수 없습니다.
  static const _tooLateUs = 40000;

  Settings _settings = const Settings();
  int? _beatAtUs;
  bool _scheduled = false;
  bool _soundReady = false;
  Timer? _timer;
  final List<Timer> _voiceTimers = [];

  bool get isArmed => _beatAtUs != null;

  /// 단조 시각 [beatAtUs]에 마지막 신호가 울리도록 준비합니다.
  ///
  /// 이미 준비된 상태에서 다시 부르면 새 시각으로 옮깁니다.
  void arm(int beatAtUs, Settings settings) {
    final previous = _beatAtUs;
    final moved = previous == null || (previous - beatAtUs).abs() > 500;
    final changed = settings.sound != _settings.sound ||
        settings.haptics != _settings.haptics ||
        settings.voice != _settings.voice ||
        settings.soundTheme != _settings.soundTheme;
    if (!moved && !changed) return;

    final themeChanged = settings.soundTheme != _settings.soundTheme;
    _beatAtUs = beatAtUs;
    _settings = settings;
    _scheduled = false;
    if (settings.sound && (!_soundReady || themeChanged)) {
      _soundReady = false;
      _prepareSound();
    }
    if (settings.voice) voice.prepare();
    _armVoice();
    _timer ??= Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
    _tick();
  }

  void disarm() {
    _beatAtUs = null;
    _scheduled = false;
    _timer?.cancel();
    _timer = null;
    _clearVoice();
    sound.cancel();
    haptics.cancel();
    voice.stop();
  }

  Future<void> _prepareSound() async {
    final theme = _settings.soundTheme;
    _soundReady = await sound.prepare(theme);
    // 준비하는 사이에 마지막 12초가 시작되었을 수 있습니다.
    if (_soundReady && theme == _settings.soundTheme && _scheduled) {
      _scheduled = false;
      _tick();
    }
  }

  void _tick() {
    final beat = _beatAtUs;
    if (beat == null) return;
    final now = _clock.nowUs();
    if (now > beat + 3000000) {
      disarm();
      return;
    }
    if (beat - now > _leadUs) return;
    if (_scheduled) {
      if (_settings.sound) sound.refresh();
      return;
    }
    _scheduled = true;
    final cues = <TimedCue>[
      for (final cue in cueSheet)
        if (beat + cue.offsetUs > now + _tooLateUs)
          (atUs: beat + cue.offsetUs, kind: cue.kind),
    ];
    if (_settings.sound && _soundReady) {
      sound.schedule(cues);
    } else {
      sound.cancel();
    }
    if (_settings.haptics) {
      haptics.schedule(cues);
    } else {
      haptics.cancel();
    }
  }

  void _armVoice() {
    _clearVoice();
    final beat = _beatAtUs;
    if (beat == null || !_settings.voice) return;
    final now = _clock.nowUs();
    for (final mark in voiceMarks) {
      final wait = beat + mark.offsetUs - now;
      if (wait < 0) continue;
      _voiceTimers.add(Timer(
          Duration(microseconds: wait), () => voice.speak(mark.text)));
    }
  }

  void _clearVoice() {
    for (final timer in _voiceTimers) {
      timer.cancel();
    }
    _voiceTimers.clear();
  }

  Future<void> dispose() async {
    disarm();
    await sound.release();
  }
}
