import AVFoundation

/// 남은 시간을 한국어로 읽어 줍니다.
final class Speech {
  private let synthesizer = AVSpeechSynthesizer()
  private lazy var voice = AVSpeechSynthesisVoice(language: "ko-KR")

  func prepare() {
    // 박자 소리와 같은 통로로 내보내, 듣고 있던 음악을 끊지 않습니다.
    synthesizer.usesApplicationAudioSession = true
    _ = voice
  }

  func speak(_ text: String) {
    synthesizer.stopSpeaking(at: .immediate)
    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = voice
    utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 1.06
    synthesizer.speak(utterance)
  }

  func stop() {
    synthesizer.stopSpeaking(at: .immediate)
  }
}
