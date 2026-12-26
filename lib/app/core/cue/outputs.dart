import '../../data/settings.dart';
import 'cue_plan.dart';

/// 예약된 신호 하나. 시각은 앱의 단조 시계 기준입니다.
typedef TimedCue = ({int atUs, CueKind kind});

/// 소리를 정해진 순간에 내는 쪽.
abstract class SoundOutput {
  /// 소리를 낼 준비를 합니다. 실패하면 false.
  Future<bool> prepare(SoundTheme theme);

  /// [cues]의 순간에 들리도록 예약합니다. 이전 예약은 지웁니다.
  void schedule(List<TimedCue> cues);

  /// 예약한 뒤 시간축이 밀렸으면 다시 맞춥니다.
  void refresh();

  void cancel();

  /// 화면과 상관없이 바로 한 번 들려줍니다.
  void play(CueKind kind);

  /// 스피커나 이어폰까지 나가는 데 걸리는 시간. 아직 모르면 null.
  int? get outputLatencyUs;

  Future<void> release();
}

/// 진동을 정해진 순간에 울리는 쪽.
abstract class HapticOutput {
  bool get isAvailable;

  void schedule(List<TimedCue> cues);

  void cancel();

  void play(CueKind kind);
}

/// 말로 알려주는 쪽.
abstract class VoiceOutput {
  void prepare();

  void speak(String text);

  void stop();
}
