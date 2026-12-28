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
    this.lead = const Duration(seconds: 12),
  }) : _clock = clock ?? MonotonicClock.instance;

  /// 뒤로 간 지 5분이 넘은 웹 페이지에서는 타이머가 1분에 한 번만 울립니다. 그래도
  /// 마지막 박자를 놓치지 않도록 이만큼 앞서 예약합니다.
  static const webLead = Duration(seconds: 75);

  final SoundOutput sound;
  final HapticOutput haptics;
  final VoiceOutput voice;
  final MonotonicClock _clock;

  /// 신호를 이만큼 앞서 예약합니다.
  final Duration lead;

  /// 이보다 가까운 신호는 제때 전달된다고 장담할 수 없습니다.
  static const _tooLateUs = 40000;

  /// 소리 장치는 이만큼 앞서 켭니다. 더 일찍 켜 두면 배터리를 쓰고, iOS에서는 뒤로
  /// 보낸 앱이 몇 시간씩 잠들지 못합니다.
  static const _soundLeadUs = 600000000;

  /// 쓸 일이 없어지고 이만큼 지나면 소리 장치를 끕니다.
  static const _soundLinger = Duration(seconds: 20);

  /// 음성 안내는 이만큼 앞서 타이머를 겁니다. 며칠 뒤로 건 타이머는 웹에서 곧바로
  /// 울려 버립니다.
  static const _voiceLeadUs = 65000000;

  /// 이보다 늦게 깨어났으면 말하지 않습니다. 앱이 멈춰 있다가 20초를 남기고 돌아왔는데
  /// "1분 남았어요"라고 하면 안 됩니다.
  static const _staleUs = 700000;

  /// 울린 뒤 이만큼은 여운이 남습니다.
  static const _ringingUs = 1000000;

  Settings _settings = const Settings();
  int? _beatAtUs;

  /// 지금 겨누는 박자로 예약을 마쳤는지.
  bool _scheduled = false;

  /// 장치에 맡겨 둔 신호가 있는지. 겨누는 박자가 바뀐 뒤에도 거둘 때까지는 남아
  /// 있습니다.
  bool _booked = false;
  bool _soundReady = false;
  bool _openingSound = false;
  int _soundRetryAtUs = 0;
  Timer? _timer;

  /// 소리 장치를 쓰고 있는 쪽들. 아무도 남지 않으면 조금 있다가 끕니다.
  final Set<Object> _soundUsers = {};
  Timer? _closing;
  final Map<int, Timer> _voiceTimers = {};
  final Set<int> _spoken = {};

  bool get isArmed => _beatAtUs != null;

  /// 단조 시각 [beatAtUs]에 마지막 신호가 울리도록 준비합니다.
  ///
  /// 이미 준비된 상태에서 다시 부르면 새 시각으로 옮깁니다.
  void arm(int beatAtUs, Settings settings) {
    final previous = _beatAtUs;
    final now = _clock.nowUs();
    if (beatAtUs < now - _ringingUs) {
      // 시계를 고쳐 보니 이미 지난 오픈이었습니다. 방금 제때 울린 것이라면 여운까지
      // 그대로 둡니다.
      if (previous != null && previous > now) disarm();
      return;
    }
    final moved = previous == null || (previous - beatAtUs).abs() > 500;
    final themeChanged = settings.soundTheme != _settings.soundTheme;
    final changed = settings.sound != _settings.sound ||
        settings.haptics != _settings.haptics ||
        settings.voice != _settings.voice ||
        themeChanged;
    if (!moved && !changed) return;

    // 시계를 조금 고쳤다고 이미 한 말을 되풀이하지 않습니다.
    if (previous == null || (previous - beatAtUs).abs() > 5000000) {
      _spoken.clear();
    }
    _beatAtUs = beatAtUs;
    _settings = settings;
    _scheduled = false;
    if (themeChanged) _soundReady = false;
    if (!settings.sound) {
      _soundReady = false;
      closeSound(this);
    }
    if (settings.voice) voice.prepare();
    _clearVoice();
    _timer ??= Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
    _tick();
  }

  void disarm() {
    _beatAtUs = null;
    _scheduled = false;
    _timer?.cancel();
    _timer = null;
    _clearVoice();
    _unbook();
    voice.stop();
    _soundReady = false;
    closeSound(this);
  }

  void _unbook() {
    _booked = false;
    sound.cancel();
    haptics.cancel();
  }

  /// 소리 장치를 켜고 [theme]을 불러옵니다. 다 쓰면 같은 [user]로 [closeSound]를
  /// 부릅니다.
  Future<bool> openSound(Object user, SoundTheme theme) {
    _hold(user);
    return sound.prepare(theme);
  }

  void _hold(Object user) {
    _soundUsers.add(user);
    _closing?.cancel();
    _closing = null;
  }

  /// [user]는 소리를 다 썼습니다. 아무도 쓰지 않게 되면 조금 있다가 장치를 끕니다.
  void closeSound(Object user) {
    if (!_soundUsers.remove(user) || _soundUsers.isNotEmpty) return;
    _closing = Timer(_soundLinger, () {
      _closing = null;
      sound.release();
    });
  }

  Future<void> _prepareSound() async {
    final theme = _settings.soundTheme;
    _openingSound = true;
    var ready = false;
    try {
      ready = await openSound(this, theme);
    } catch (error, stack) {
      Zone.current.handleUncaughtError(error, stack);
    }
    _openingSound = false;
    if (!ready) _soundRetryAtUs = _clock.nowUs() + 5000000;
    // 준비하는 사이에 끝났거나 설정이 바뀌었을 수 있습니다.
    if (_beatAtUs == null || !_settings.sound) return closeSound(this);
    // 끝났다가 다시 시작했을 수도 있습니다. 그때 걸어 둔 끄기를 거둡니다.
    _hold(this);
    if (theme != _settings.soundTheme) return;
    _soundReady = ready;
    // 준비하는 사이에 마지막 12초가 시작되었으면 소리만 빠진 채 예약되어 있습니다.
    if (ready && _scheduled) {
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
    final left = beat - now;
    if (_settings.sound &&
        !_soundReady &&
        !_openingSound &&
        left <= _soundLeadUs &&
        now >= _soundRetryAtUs) {
      _prepareSound();
    }
    if (_settings.voice) _bookVoice(beat, now);
    if (left > lead.inMicroseconds) {
      // 오픈이 뒤로 밀렸습니다. 먼저 예약해 둔 것이 옛 시각에 울리지 않게 거둡니다.
      if (_booked) _unbook();
      return;
    }
    if (_scheduled) {
      if (_settings.sound) sound.refresh();
      return;
    }
    _scheduled = _booked = true;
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

  void _bookVoice(int beat, int now) {
    for (final mark in voiceMarks) {
      final wait = beat + mark.offsetUs - now;
      if (wait < 0 ||
          wait > _voiceLeadUs ||
          _voiceTimers.containsKey(mark.offsetUs) ||
          _spoken.contains(mark.offsetUs)) {
        continue;
      }
      _voiceTimers[mark.offsetUs] = Timer(Duration(microseconds: wait), () {
        _spoken.add(mark.offsetUs);
        final late = _clock.nowUs() - beat - mark.offsetUs;
        if (late < _staleUs) voice.speak(mark.text);
      });
    }
  }

  void _clearVoice() {
    for (final timer in _voiceTimers.values) {
      timer.cancel();
    }
    _voiceTimers.clear();
  }

  Future<void> dispose() async {
    disarm();
    _closing?.cancel();
    await sound.release();
  }
}
