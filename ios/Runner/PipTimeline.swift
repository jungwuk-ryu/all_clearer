import Foundation

/// 작은 창이 그려야 하는 모든 것. 시각은 앱의 단조 시계(마이크로초) 기준입니다.
struct PipScene {
  var title: String

  /// 서버 시계로 오픈하는 순간.
  var openAt: Int64

  /// 누르라는 신호가 울리는 순간.
  var beatAt: Int64

  /// 단조 시계에 더하면 서버 시각(epoch)이 되는 값.
  var clockOffset: Int64

  /// 열리는 순간 화면을 환하게 밝힐지.
  var flash: Bool
}

/// 앱의 단조 시계. Dart 쪽 `MonotonicClock`과 같은 시계를 읽으므로, 채널을 건너오는
/// 데 걸린 시간과 상관없이 같은 순간을 가리킵니다.
enum AppClock {
  static func nowUs() -> Int64 {
    #if canImport(Darwin)
      return Int64(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) / 1000)
    #else
      var spec = timespec()
      clock_gettime(CLOCK_MONOTONIC, &spec)
      return Int64(spec.tv_sec) * 1_000_000 + Int64(spec.tv_nsec) / 1000
    #endif
  }
}

/// 신호의 종류. 순서가 Dart의 `CueKind`와 같아야 합니다.
enum CueKind: Int, CaseIterable {
  case tick, beat, half, go
}

/// 남은 시간을 적는 방법과 박자. Dart의 `countdownText`, `ballHeight`,
/// `beatPulse`와 똑같이 움직여야 앱과 작은 창이 한 박자로 보입니다.
/// (`test/native/pip_timeline_test.dart`가 두 쪽의 값을 비교합니다.)
enum PipTimeline {
  struct Label: Equatable {
    let text: String

    /// 글자의 폭(25~151)과 굵기(100~1000).
    let width: Double
    let weight: Double
  }

  private static let second: Int64 = 1_000_000
  private static let openFor: Int64 = 2_600_000

  static func label(left: Int64, beat: Int64, now: Int64) -> Label {
    if beat <= 0 {
      if beat > -openFor { return Label(text: "GO", width: 151, weight: 1000) }
      let past = -left
      if past < 60 * second {
        return Label(text: "+" + tenths(past), width: 100, weight: 620)
      }
      return Label(text: "+" + clock(past / second), width: 84, weight: 560)
    }
    if beat <= 10 * second {
      let n = (beat + second - 1) / second
      let t = Double(10 - n) / 9
      return Label(text: "\(n)", width: 112 + 39 * t, weight: (720 + 280 * t).rounded())
    }
    if left < 60 * second {
      return Label(text: tenths(left), width: 104, weight: 660)
    }
    let seconds = (left + second - 1) / second
    if seconds < 3600 { return Label(text: clock(seconds), width: 96, weight: 600) }
    if seconds < 86400 { return Label(text: clock(seconds), width: 70, weight: 540) }
    return Label(text: "D-\(day(now + left) - day(now))", width: 96, weight: 620)
  }

  /// 한국 달력으로 며칠째인지.
  private static func day(_ epoch: Int64) -> Int64 {
    let kst = epoch + 9 * 3600 * second
    let length = 86400 * second
    return kst >= 0 ? kst / length : (kst - length + 1) / length
  }

  private static func tenths(_ us: Int64) -> String {
    let t = us / 100_000
    return "\(t / 10).\(t % 10)"
  }

  private static func clock(_ seconds: Int64) -> String {
    let h = seconds / 3600
    let m = seconds % 3600 / 60
    let s = two(seconds % 60)
    return h > 0 ? "\(h):\(two(m)):\(s)" : "\(m):\(s)"
  }

  private static func two(_ v: Int64) -> String { v < 10 ? "0\(v)" : "\(v)" }

  /// 마지막 10초의 악보. 끝을 0으로 한 상대 시각입니다.
  static let sheet: [(at: Int64, kind: CueKind)] = [
    (-10_000_000, .tick), (-9_000_000, .tick), (-8_000_000, .tick),
    (-7_000_000, .tick), (-6_000_000, .tick), (-5_000_000, .beat),
    (-4_000_000, .beat), (-3_000_000, .beat), (-2_500_000, .half),
    (-2_000_000, .beat), (-1_500_000, .half), (-1_000_000, .beat),
    (-500_000, .half), (0, .go),
  ]

  /// 해가 선(0)에서 얼마나 떠 있는지. 꼭대기가 1입니다.
  static func ballHeight(_ offset: Int64) -> Double {
    if offset >= 0 { return 0 }
    let half = offset > -3 * second
    let period: Int64 = half ? 500_000 : second
    var rest = offset % period
    if rest < 0 { rest += period }
    let phase = Double(rest) / Double(period)
    return 4 * phase * (1 - phase) * (half ? 0.62 : 1)
  }

  /// 박이 울린 직후 1이었다가 빠르게 잦아드는 값.
  static func beatPulse(_ offset: Int64) -> Double {
    guard let last = sheet.last(where: { $0.at <= offset }) else { return 0 }
    let strength: Double
    switch last.kind {
    case .tick: strength = 0.5
    case .beat, .go: strength = 1
    case .half: strength = 0.42
    }
    return strength * exp(-Double(offset - last.at) / 110_000)
  }

  /// 지평선의 밝기. 한 시간 전에는 어스름, 직전에는 환합니다.
  static func energy(beat: Int64) -> Double {
    let left = Double(beat) / 1e6
    if left <= 0 { return 1 }
    let t = 1 - log(left + 1) / log(3600)
    return 0.10 + 0.84 * min(max(t, 0), 1)
  }

  /// 열린 뒤 빛이 차오르는 정도.
  static func flood(_ offset: Int64, flash: Bool) -> Double {
    if offset < 0 { return 0 }
    let t = Double(offset) / 1e6
    let up = min(max(t / 0.09, 0), 1)
    let down = min(max((t - 1.7) / 0.9, 0), 1)
    let ease = down * down * (3 - 2 * down)
    return (flash ? 1 : 0.42) * up * (1 - ease)
  }
}
