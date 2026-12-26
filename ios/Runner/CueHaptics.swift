import CoreHaptics
import UIKit

/// 정해진 순간에 진동을 울립니다.
///
/// 마지막 10초의 박자를 하나의 무늬로 만들어 진동 엔진의 시간축에 통째로 맡깁니다.
/// 박마다 "지금 울려"라고 시키지 않으므로 화면이 바빠도 박자가 밀리지 않습니다.
final class CueHaptics {
  private struct Cue {
    let at: Int64
    let kind: CueKind
  }

  private let isSupported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
  private var engine: CHHapticEngine?
  private var player: CHHapticPatternPlayer?
  private var cues: [Cue] = []
  private var wake: DispatchWorkItem?
  private var observer: NSObjectProtocol?

  /// 진동자가 손에 느껴질 만큼 움직이는 데 걸리는 시간.
  private static let motorLead: Int64 = 6_000

  /// 진동 엔진은 켜 두면 전기를 쓰므로 이만큼 앞두고 켭니다.
  private static let warmUp: Int64 = 15_000_000

  init() {
    guard isSupported else { return }
    // 다른 앱에 다녀오면 진동 엔진이 꺼져 있습니다. 남은 박자를 다시 맡깁니다.
    observer = NotificationCenter.default.addObserver(
      forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
    ) { [weak self] _ in self?.book() }
  }

  deinit {
    if let observer { NotificationCenter.default.removeObserver(observer) }
  }

  /// `at`은 앱의 단조 시계 기준입니다. 그 시계를 함께 쓸 수 없을 때(`shared`가
  /// false)는 요청을 보낸 순간인 `now`를 기준으로 옮깁니다.
  func schedule(at: [Int64], kinds: [Int], now: Int64, shared: Bool) {
    cancel()
    let shift = shared ? 0 : AppClock.nowUs() - now
    cues = zip(at, kinds).compactMap { at, kind in
      CueKind(rawValue: kind).map { Cue(at: at + shift, kind: $0) }
    }
    book()
  }

  func cancel() {
    wake?.cancel()
    wake = nil
    try? player?.stop(atTime: CHHapticTimeImmediate)
    player = nil
    cues = []
  }

  func play(kind: Int) {
    guard isSupported, let kind = CueKind(rawValue: kind) else { return }
    guard let engine = running(),
      let pattern = try? CHHapticPattern(events: Self.events(kind, at: 0), parameters: [])
    else { return }
    try? engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
  }

  private func book() {
    guard isSupported else { return }
    wake?.cancel()
    wake = nil
    try? player?.stop(atTime: CHHapticTimeImmediate)
    player = nil

    let now = AppClock.nowUs()
    let rest = cues.filter { $0.at > now + 20_000 }
    guard let first = rest.first else { return }
    if first.at - now > Self.warmUp {
      let item = DispatchWorkItem { [weak self] in self?.book() }
      wake = item
      let wait = Double(first.at - now - Self.warmUp + 1_000_000) / 1e6
      DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: item)
      return
    }
    // 앱이 뒤에 있으면 진동을 쓸 수 없습니다. 돌아오면 다시 시도합니다.
    guard let engine = running() else { return }
    let events = rest.flatMap {
      Self.events($0.kind, at: Double($0.at - first.at) / 1e6)
    }
    guard let pattern = try? CHHapticPattern(events: events, parameters: []),
      let player = try? engine.makePlayer(with: pattern)
    else { return }
    // 엔진 시각과 앱 시각을 바로 이어서 읽어 둘의 차이를 구합니다.
    let start = engine.currentTime + Double(first.at - Self.motorLead - AppClock.nowUs()) / 1e6
    do {
      try player.start(atTime: start)
      self.player = player
    } catch {
      self.engine = nil
    }
  }

  private func running() -> CHHapticEngine? {
    if engine == nil {
      engine = try? CHHapticEngine()
      // 소리는 따로 내므로 진동만 다루게 해서 지연을 줄입니다.
      engine?.playsHapticsOnly = true
      engine?.stoppedHandler = { [weak self] _ in
        DispatchQueue.main.async { self?.player = nil }
      }
      engine?.resetHandler = { [weak self] in
        DispatchQueue.main.async {
          self?.engine = nil
          self?.book()
        }
      }
    }
    do {
      try engine?.start()
      return engine
    } catch {
      engine = nil
      return nil
    }
  }

  private static func events(_ kind: CueKind, at time: TimeInterval) -> [CHHapticEvent] {
    func tap(_ strength: Float, _ sharpness: Float) -> CHHapticEvent {
      CHHapticEvent(
        eventType: .hapticTransient,
        parameters: [
          CHHapticEventParameter(parameterID: .hapticIntensity, value: strength),
          CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ],
        relativeTime: time)
    }
    switch kind {
    case .tick: return [tap(0.55, 0.9)]
    case .beat: return [tap(1, 0.6)]
    case .half: return [tap(0.42, 1)]
    case .go:
      let hum = CHHapticEvent(
        eventType: .hapticContinuous,
        parameters: [
          CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
          CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.5),
        ],
        relativeTime: time,
        duration: 0.32)
      return [tap(1, 0.8), hum]
    }
  }
}
