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

  @override
  Future<bool> prepare(SoundTheme theme) async {
    prepared++;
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
  int? get outputLatencyUs => null;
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
  void run(void Function(FakeAsync async, CueEngine engine, FakeSound sound,
          FakeHaptics haptics, FakeVoice voice)
      body) {
    fakeAsync((async) {
      final sound = FakeSound();
      final haptics = FakeHaptics();
      final voice = FakeVoice();
      final engine = CueEngine(
          sound: sound,
          haptics: haptics,
          voice: voice,
          clock: AsyncClock(async));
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
      engine
        ..openSound(SoundTheme.values.last)
        ..closeSound();
      async.elapse(const Duration(minutes: 1));
      expect(sound.released, 0);
    });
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
    test('들쭉날쭉한 엔진 시간에서 버퍼 경계를 찾아낸다', () {
      const buffer = 21333;
      final timeline = AudioTimeline(bufferUs: buffer);
      final random = math.Random(3);
      // 엔진 시간 0인 버퍼가 단조 시각 5,000,000에 섞였다고 하면
      const origin = 5000000;
      var t = origin + 1000000;
      for (var i = 0; i < 120; i++) {
        t += 3000 + random.nextInt(9000);
        final mixed = (t - origin) ~/ buffer * buffer;
        timeline.observe(t, mixed);
      }
      final at = t + 3000000;
      final engine = timeline.engineTimeFor(at, latencyUs: 30000);
      // 엔진 시간 E의 표본은 origin + E + buffer에 장치로 나가 30ms 뒤 들립니다.
      expect(origin + engine + buffer + 30000, closeTo(at, 900));
    });

    test('장치가 다시 시작되면 예전 기준을 버린다', () {
      final timeline = AudioTimeline(bufferUs: 20000);
      for (var i = 0; i < 20; i++) {
        timeline.observe(1000000 + i * 10000, i * 10000);
      }
      for (var i = 0; i < 20; i++) {
        timeline.observe(3000000 + i * 10000, i * 10000);
      }
      expect(timeline.engineTimeFor(4000000, latencyUs: 0), 4000000 - 3000000 - 20000);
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
