import Testing

@testable import Runner

/// 작은 창의 시간표. Dart와 값이 같은지는 `test/native/pip_timeline_test.dart`가 봅니다.
struct PipTimelineTests {
  private let second: Int64 = 1_000_000

  private func text(left: Int64, beat: Int64? = nil) -> String {
    PipTimeline.label(left: left, beat: beat ?? left, now: 0).text
  }

  @Test func countsDown() {
    #expect(text(left: 3600 * second) == "1:00:00")
    #expect(text(left: 61 * second) == "1:01")
    #expect(text(left: 59_940_000) == "59.9")
    #expect(text(left: 3 * second) == "3")
    #expect(text(left: 2_999_999) == "3")
  }

  @Test func opensOnTheBeatNotOnTheClock() {
    #expect(text(left: 20_000, beat: 0) == "GO")
    #expect(text(left: -2_000_000, beat: -2_000_000) == "GO")
    #expect(text(left: -5 * second) == "+5.0")
  }

  @Test func ballTouchesTheLineOnEveryBeat() {
    for n: Int64 in 0...10 {
      #expect(PipTimeline.ballHeight(-n * second) == 0)
    }
    #expect(PipTimeline.ballHeight(-5_500_000) == 1)
  }
}
