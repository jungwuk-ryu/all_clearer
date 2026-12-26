import '../core/cue/outputs.dart';
import 'native_channel.dart';

VoiceOutput createVoiceOutput() => NativeVoice();

class NativeVoice implements VoiceOutput {
  @override
  void prepare() => NativeChannel.call<void>('speech.prepare');

  @override
  void speak(String text) =>
      NativeChannel.call<void>('speech.speak', {'text': text});

  @override
  void stop() => NativeChannel.call<void>('speech.stop');
}
