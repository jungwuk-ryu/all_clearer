import 'package:web/web.dart' as web;

import '../core/cue/outputs.dart';

VoiceOutput createVoiceOutput() => WebVoice();

class WebVoice implements VoiceOutput {
  @override
  void prepare() {}

  @override
  void speak(String text) {
    try {
      final utterance = web.SpeechSynthesisUtterance(text)
        ..lang = 'ko-KR'
        ..rate = 1.1;
      web.window.speechSynthesis
        ..cancel()
        ..speak(utterance);
    } catch (_) {
      // 음성 합성을 지원하지 않는 브라우저.
    }
  }

  @override
  void stop() {
    try {
      web.window.speechSynthesis.cancel();
    } catch (_) {}
  }
}
