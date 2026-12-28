import 'dart:async';
import 'dart:math' as math;

import 'package:allclearer/app/core/cue/audio_timeline.dart';
import 'package:allclearer/app/core/cue/beat_synth.dart';
import 'package:allclearer/app/core/cue/cue_engine.dart';
import 'package:allclearer/app/core/cue/cue_plan.dart';
import 'package:allclearer/app/core/cue/outputs.dart';
import 'package:allclearer/app/core/time/monotonic_clock.dart';
import 'package:allclearer/app/data/settings.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeSound implements SoundOutput {
  List<TimedCue> cues = const [];
  int prepared = 0;
  int refreshed = 0;
  int cancelled = 0;
  int released = 0;

  /// 장치가 켜지지 않는 기기.
  bool broken = false;

  /// 켜다가 아예 터지는 기기.
  bool explodes = false;

  /// 켜는 데 걸리는 시간.
  Duration takes = Duration.zero;

  @override
  Future<bool> prepare(SoundTheme theme) async {
    prepared++;
    if (takes > Duration.zero) await Future<void>.delayed(takes);
    if (explodes) throw StateError('no device');
    return !broken;
  }

  @override
  void schedule(List<TimedCue> cues) => this.cues = cues;
  @override
  void refresh() => refreshed++;
  @override
  void cancel() {
    cancelled++;
    cues = const [];
  }

  @override
  void play(CueKind kind) {}
  @override
  Future<void> release() async => released++;
}

class FakeHaptics implements HapticOutput {
  List<TimedCue> cues = const [];
  @override
  bool get isAvailable => true;
  @override
  void schedule(List<TimedCue> cues) => this.cues = cues;
  @override
  void cancel() => cues = const [];
  @override
  void play(CueKind kind) {}
}

class FakeVoice implements VoiceOutput {
  final spoken = <String>[];
  @override
  void prepare() {}
  @override
  void speak(String text) => spoken.add(text);
  @override
  void stop() {}
}

/// fake_async가 흘려보내는 시간을 그대로 읽는 시계.
class AsyncClock extends MonotonicClock {
  AsyncClock(this.async);
  final FakeAsync async;
  @override
  int nowUs() => async.elapsed.inMicroseconds;
  @override
  bool get survivesSleep => true;
  @override
  bool get isNative => false;
}

void main() {
  void run(
      void Function(FakeAsync async, CueEngine engine, FakeSound sound,
              FakeHaptics haptics, FakeVoice voice)
          body,
      {Duration lead = const Duration(seconds: 12)}) {
    fakeAsync((async) {
      final sound = FakeSound();
      final haptics = FakeHaptics();
      final voice = FakeVoice();
      final engine = CueEngine(
          sound: sound,
          haptics: haptics,
          voice: voice,
          clock: AsyncClock(async),
          lead: lead);
      body(async, engine, sound, haptics, voice);
      engine.disarm();
    });
  }

  test('마지막 12초에 들어서면 신호를 한꺼번에 예약한다', () {
    run((async, engine, sound, haptics, voice) {
      const beat = 70000000;
      engine.arm(beat, const Settings());
      async.elapse(const Duration(seconds: 57));
      expect(sound.cues, isEmpty);
      async.elapse(const Duration(seconds: 2));
      expect(sound.cues, hasLength(cueSheet.length));
      expect(sound.cues.last, (atUs: beat, kind: CueKind.go));
      expect(haptics.cues.map((c) => c.atUs), sound.cues.map((c) => c.atUs));
      async.elapse(const Duration(seconds: 12));
      expect(voice.spoken, ['1분 남았어요', '30초 남았어요', '준비하세요']);
    });
  });

  test('카운트다운 도중에 들어와도 남은 신호만 예약한다', () {
    run((async, engine, sound, haptics, voice) {
      engine.arm(2700000, const Settings());
      async.flushMicrotasks();
      expect(sound.cues.map((c) => c.atUs - 2700000),
          [-2500000, -2000000, -1500000, -1000000, -500000, 0]);
    });
  });

  test('시계가 다시 맞춰지면 새 시각으로 옮긴다', () {
    run((async, engine, sound, haptics, voice) {
      engine.arm(9000000, const Settings());
      async.elapse(const Duration(seconds: 1));
      engine.arm(9012000, const Settings());
      expect(sound.cues.last.atUs, 9012000);
      // 0.5ms도 안 되는 차이로는 다시 예약하지 않습니다.
      final before = sound.cues;
      engine.arm(9012300, const Settings());
      expect(identical(sound.cues, before), isTrue);
    });
  });

  test('오픈이 뒤로 밀리면 예약해 둔 것을 거두고 새 시각에 울린다', () {
    for (final lead in const [Duration(seconds: 12), CueEngine.webLead]) {
      run((async, engine, sound, haptics, voice) {
        engine.arm(11000000, const Settings());
        async.elapse(const Duration(seconds: 1));
        expect(sound.cues, isNotEmpty);
        engine.arm(610000000, const Settings());
        expect(sound.cues, isEmpty, reason: '$lead');
        expect(haptics.cues, isEmpty, reason: '$lead');
        async.elapse(const Duration(seconds: 599));
        expect(sound.cues.last.atUs, 610000000);
        expect(haptics.cues.last.atUs, 610000000);
      }, lead: lead);
    }
  });

  test('시계를 고쳐 보니 이미 지난 오픈이면 울리지 않는다', () {
    run((async, engine, sound, haptics, voice) {
      async.elapse(const Duration(minutes: 1));
      engine.arm(71000000, const Settings());
      async.elapse(const Duration(seconds: 2));
      expect(sound.cues, isNotEmpty);
      engine.arm(30000000, const Settings());
      expect(engine.isArmed, isFalse);
      expect(sound.cues, isEmpty);
      expect(haptics.cues, isEmpty);
      async.elapse(const Duration(seconds: 30));
      expect(voice.spoken, isEmpty);
    });
  });

  test('제때 울린 뒤에 시계가 고쳐져도 여운을 자르지 않는다', () {
    run((async, engine, sound, haptics, voice) {
      engine.arm(5000000, const Settings());
      async.elapse(const Duration(milliseconds: 6500));
      final cancelled = sound.cancelled;
      engine.arm(4990000, const Settings());
      expect(sound.cancelled, cancelled);
      expect(sound.cues, isNotEmpty);
      async.elapse(const Duration(seconds: 2));
      expect(engine.isArmed, isFalse);
    });
  });

  test('소리와 진동은 따로 끌 수 있다', () {
    run((async, engine, sound, haptics, voice) {
      engine.arm(8000000, const Settings(sound: false, voice: false));
      async.elapse(const Duration(milliseconds: 300));
      expect(sound.prepared, 0);
      expect(sound.cues, isEmpty);
      expect(haptics.cues, isNotEmpty);
      engine.arm(8000000, const Settings(haptics: false, voice: false));
      async.elapse(const Duration(milliseconds: 300));
      expect(sound.cues, isNotEmpty);
      expect(haptics.cues, isEmpty);
      expect(voice.spoken, isEmpty);
    });
  });

  test('끝나면 스스로 정리한다', () {
    run((async, engine, sound, haptics, voice) {
      engine.arm(1000000, const Settings());
      async.elapse(const Duration(seconds: 5));
      expect(engine.isArmed, isFalse);
      expect(async.periodicTimerCount, 0);
      expect(sound.released, 0);
      async.elapse(const Duration(seconds: 20));
      expect(sound.released, 1);
    });
  });

  test('소리 장치는 10분 전에 켠다', () {
    run((async, engine, sound, haptics, voice) {
      engine.arm(3600000000, const Settings());
      async.elapse(const Duration(minutes: 49));
      expect(sound.prepared, 0);
      async.elapse(const Duration(minutes: 2));
      expect(sound.prepared, 1);
      // 켠 채로 다른 소리를 들어 봐도 꺼지지 않습니다.
      final sheet = Object();
      engine
        ..openSound(sheet, SoundTheme.values.last)
        ..closeSound(sheet);
      async.elapse(const Duration(minutes: 1));
      expect(sound.released, 0);
    });
  });

  group('소리 장치는 쓰는 쪽이 남아 있는 한 끄지 않는다', () {
    const themes = SoundTheme.values;

    test('소리를 연달아 들어 보아도', () {
      run((async, engine, sound, haptics, voice) {
        const beat = 300000000;
        sound.takes = const Duration(milliseconds: 400);
        engine.arm(beat, const Settings());
        async.elapse(const Duration(seconds: 2));
        final sheet = Object();
        // 하나를 듣고 0.7초 만에 다른 것을 누릅니다. 앞의 것은 그 뒤에 닫습니다.
        engine
          ..arm(beat, Settings(soundTheme: themes[1]))
          ..openSound(sheet, themes[1]);
        async.elapse(const Duration(milliseconds: 700));
        engine
          ..arm(beat, Settings(soundTheme: themes[2]))
          ..openSound(sheet, themes[2]);
        async.elapse(const Duration(milliseconds: 200));
        engine.closeSound(sheet);
        async.elapse(const Duration(minutes: 1));
        expect(sound.released, 0);
        async.elapse(const Duration(minutes: 3, seconds: 50));
        expect(sound.cues, isNotEmpty);
      });
    });

    test('켜는 도중에 다른 티켓으로 바꾸어도', () {
      run((async, engine, sound, haptics, voice) {
        sound.takes = const Duration(milliseconds: 600);
        engine.arm(300000000, const Settings());
        async.elapse(const Duration(milliseconds: 300));
        engine
          ..disarm()
          ..arm(301000000, const Settings());
        async.elapse(const Duration(minutes: 1));
        expect(sound.released, 0);
        async.elapse(const Duration(minutes: 3, seconds: 55));
        expect(sound.cues.last.atUs, 301000000);
      });
    });

    test('연습하는 동안 뒤에 있던 카운트다운이 끝나도', () {
      run((async, engine, sound, haptics, voice) {
        engine.arm(5000000, const Settings());
        async.elapse(const Duration(seconds: 1));
        final drill = Object();
        engine.openSound(drill, themes.first);
        async.elapse(const Duration(minutes: 1));
        expect(engine.isArmed, isFalse);
        expect(sound.released, 0);
        engine.closeSound(drill);
        async.elapse(const Duration(seconds: 21));
        expect(sound.released, 1);
      });
    });
  });

  test('소리 장치를 켜다 터져도 멈추지 않고 다시 해 본다', () {
    final reported = <Object>[];
    runZonedGuarded(() {
      run((async, engine, sound, haptics, voice) {
        sound.explodes = true;
        engine.arm(60000000, const Settings());
        async.elapse(const Duration(seconds: 4));
        expect(sound.prepared, 1);
        sound.explodes = false;
        async.elapse(const Duration(seconds: 50));
        expect(sound.prepared, 2);
        expect(sound.cues, isNotEmpty);
      });
    }, (error, _) => reported.add(error));
    expect(reported.single, isA<StateError>());
  });

  test('멈춰 있다가 뒤늦게 깨어났으면 지난 말은 하지 않는다', () {
    run((async, engine, sound, haptics, voice) {
      engine.arm(61000000, const Settings());
      async.elapse(const Duration(milliseconds: 500));
      // 앱이 멈춘 40초 동안 시계만 흘렀습니다.
      async.elapseBlocking(const Duration(seconds: 40));
      async.elapse(const Duration(milliseconds: 500));
      expect(voice.spoken, isEmpty);
      async.elapse(const Duration(seconds: 11));
      expect(voice.spoken, ['준비하세요']);
    });
  });

  test('뒤로 간 웹 페이지가 1분에 한 번만 깨어나도 신호를 예약해 둔다', () {
    run((async, engine, sound, haptics, voice) {
      engine.arm(130000000, const Settings());
      async.flushMicrotasks();
      for (var minute = 0; minute < 2; minute++) {
        async.elapseBlocking(const Duration(seconds: 59, milliseconds: 750));
        async.elapse(const Duration(milliseconds: 250));
      }
      expect(sound.cues, hasLength(cueSheet.length));
    }, lead: CueEngine.webLead);
  });

  test('소리 장치가 켜지지 않으면 5초마다 다시 해 본다', () {
    run((async, engine, sound, haptics, voice) {
      sound.broken = true;
      engine.arm(14000000, const Settings());
      async.elapse(const Duration(milliseconds: 4900));
      expect(sound.prepared, 1);
      sound.broken = false;
      async.elapse(const Duration(milliseconds: 400));
      expect(sound.prepared, 2);
      // 이미 마지막 12초에 들어섰으므로 남은 신호를 곧바로 예약합니다.
      expect(sound.cues.last.atUs, 14000000);
    });
  });

  test('시계를 고쳐도 같은 말을 두 번 하지 않는다', () {
    run((async, engine, sound, haptics, voice) {
      engine.arm(61000000, const Settings());
      async.elapse(const Duration(milliseconds: 1002));
      expect(voice.spoken, ['1분 남았어요']);
      engine.arm(61008000, const Settings());
      async.elapse(const Duration(seconds: 1));
      expect(voice.spoken, ['1분 남았어요']);
    });
  });

  test('먼 티켓에는 긴 타이머를 걸지 않는다', () {
    run((async, engine, sound, haptics, voice) {
      // 웹의 타이머는 24.8일이 넘으면 곧바로 울립니다.
      engine.arm(const Duration(days: 60).inMicroseconds, const Settings());
      async.elapse(const Duration(seconds: 1));
      expect(async.nonPeriodicTimerCount, 0);
      expect(voice.spoken, isEmpty);
    });
  });

  test('공은 박자마다 선에 닿는다', () {
    for (final cue in cueSheet) {
      expect(ballHeight(cue.offsetUs), closeTo(0, 1e-9),
          reason: '${cue.offsetUs}');
    }
    expect(ballHeight(-4500000), closeTo(1, 1e-9));
    expect(ballHeight(-250000), closeTo(.62, 1e-9));
    expect(ballHeight(10), 0);
  });

  group('AudioTimeline', () {
    /// 장치가 한 번에 가져가는 표본 수. 기기마다 다릅니다.
    const callbacks = [96, 144, 192, 240, 256, 480, 512, 557, 960, 1024, 1920, 2048];

    test('안드로이드: 기기가 소리를 어떤 크기로 가져가도 들리는 때를 맞힌다', () {
      for (final callback in callbacks) {
        final device = _Device(block: 487, callback: callback, latencyUs: 34000, seed: callback);
        final timeline = AudioTimeline(blockUs: 487 * 1000000 ~/ 48000);
        device.run(forUs: 1500000, everyUs: 9000, read: (at) {
          timeline.observeQueue(at, device.engineUs, device.remainingUs(at));
        });
        expect(timeline.offsetUs!, closeTo(device.offsetUs, 1800), reason: '$callback');
      }
    });

    test('iOS: 부탁한 크기나 그 배수로 가져가면 들리는 때를 맞힌다', () {
      for (final callback in [512, 1024, 4096]) {
        final device = _Device(block: 512, callback: callback, latencyUs: 21000, seed: callback);
        final timeline = AudioTimeline(blockUs: 512 * 1000000 ~/ 48000);
        device.run(forUs: 1500000, everyUs: 9000, read: (at) {
          timeline.observe(at, device.engineUs, 21000);
        });
        expect(timeline.offsetUs!, closeTo(device.offsetUs, 1500), reason: '$callback');
      }
    });

    test('소리가 끊겨 밀리면 1초 안에 따라간다', () {
      for (final queue in [true, false]) {
        final device = _Device(block: 512, callback: 192, latencyUs: 30000, seed: 9);
        final timeline = AudioTimeline(blockUs: 512 * 1000000 ~/ 48000);
        void read(int at) => queue
            ? timeline.observeQueue(at, device.engineUs, device.remainingUs(at))
            : timeline.observe(at, device.engineUs, 30000);
        device.run(forUs: 3000000, everyUs: 9000, read: read);
        final before = timeline.offsetUs!;
        device.stall(40000);
        device.run(forUs: 1000000, everyUs: 9000, read: read);
        expect(timeline.offsetUs! - before, closeTo(40000, 2500), reason: 'queue: $queue');
      }
    });

    test('읽은 것이 모자라면 모른다고 한다', () {
      final timeline = AudioTimeline(blockUs: 10000);
      expect(timeline.offsetUs, isNull);
      for (var i = 0; i < 7; i++) {
        timeline.observe(i * 9000, i * 9000, 20000);
      }
      expect(timeline.offsetUs, isNull);
    });
  });

  group('BeatSynth', () {
    test('첫 2ms 안에 바로 터지고 찌그러지지 않는다', () {
      for (final theme in SoundTheme.values) {
        for (final kind in CueKind.values) {
          final s = BeatSynth.render(theme, kind);
          final peak = s.map((v) => v.abs()).reduce(math.max);
          final attack =
              s.take(BeatSynth.sampleRate ~/ 500).map((v) => v.abs()).reduce(math.max);
          expect(peak, lessThanOrEqualTo(1.0));
          expect(attack, greaterThan(peak * .45), reason: '$theme $kind');
          expect(s.last.abs(), lessThan(.001));
        }
      }
    });

    test('WAV 머리말이 올바르다', () {
      final wav = BeatSynth.wav(SoundTheme.wood, CueKind.beat);
      expect(String.fromCharCodes(wav.take(4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 16)), 'WAVEfmt ');
      expect(wav.length, 44 + BeatSynth.render(SoundTheme.wood, CueKind.beat).length * 2);
    });
  });
}

/// 소리를 [block]개씩 섞어 두고 [callback]개씩 가져가는 가짜 장치.
///
/// 실제 엔진(miniaudio)처럼 한 묶음을 다 넘기는 즉시 다음 묶음을 섞습니다.
class _Device {
  _Device({
    required this.block,
    required this.callback,
    required this.latencyUs,
    required int seed,
  }) : _random = math.Random(seed);

  static const rate = 48000;

  final int block;
  final int callback;
  final int latencyUs;
  final math.Random _random;

  static const _startUs = 7000000;

  int _nowUs = _startUs;
  int _originUs = _startUs;
  int _delivered = 0;
  int _mixed = 0;
  int _ready = 0;
  double _nextUs = _startUs.toDouble();

  int _us(num frames) => (frames * 1000000 / rate).round();

  int get engineUs => _us(_mixed);

  /// 엔진 시간 0의 소리가 실제로 들리는 때.
  int get offsetUs => _originUs + latencyUs;

  /// 넘긴 소리가 모두 나가기까지 남은 시간. 장치의 기록은 조금씩 흔들립니다.
  int remainingUs(int at) =>
      offsetUs + _us(_delivered) - at + _random.nextInt(600) - 300;

  /// 장치가 [us] 동안 소리를 가져가지 못했습니다.
  void stall(int us) {
    _nowUs += us;
    _nextUs += us;
    _originUs += us;
  }

  void _pull() {
    var need = callback;
    if (_ready == 0) {
      _mixed += block;
      _ready = block;
    }
    while (need > 0) {
      final n = math.min(need, _ready);
      need -= n;
      _ready -= n;
      _delivered += n;
      if (_ready == 0) {
        _mixed += block;
        _ready = block;
      }
    }
  }

  void run({
    required int forUs,
    required int everyUs,
    required void Function(int at) read,
  }) {
    final end = _nowUs + forUs;
    while (_nowUs < end) {
      _nowUs += everyUs + _random.nextInt(4000);
      while (_nextUs <= _nowUs) {
        _pull();
        _nextUs += callback * 1000000 / rate;
      }
      read(_nowUs);
    }
  }
}
