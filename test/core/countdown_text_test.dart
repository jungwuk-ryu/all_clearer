import 'package:allclearer/app/core/time/monotonic_clock.dart';
import 'package:allclearer/app/core/timing/countdown_text.dart';
import 'package:allclearer/app/core/timing/event_clock.dart';
import 'package:allclearer/app/core/timing/kst.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const second = 1000000;

  String at(DateTime now, DateTime open) {
    final left = open.epochUs - now.epochUs;
    return countdownText(left, left, nowUs: now.epochUs).text;
  }

  String left(int us, {int beat = 0}) =>
      countdownText(us, us + beat, nowUs: 0).text;

  group('남은 시간', () {
    test('하루가 넘으면 달력으로 센 디데이', () {
      final open = kst(2027, 1, 8, 20);
      expect(at(kst(2027, 1, 5, 9), open), 'D-3');
      // 71시간이 남았어도 달력으로는 사흘 전입니다.
      expect(at(kst(2027, 1, 5, 21), open), 'D-3');
      expect(at(kst(2027, 1, 6, 0, 0, 1), open), 'D-2');
      expect(at(kst(2027, 1, 7, 19), open), 'D-1');
    });

    test('하루 안쪽이면 시계처럼', () {
      expect(left(18 * 60 * second), '18:00');
      expect(left(3600 * second), '1:00:00');
      expect(left(60 * second), '1:00');
      // 초가 바뀌기 전까지는 남은 초를 올려 적습니다.
      expect(left(60 * second + 1), '1:01');
    });

    test('1분 안쪽이면 0.1초까지, 60.0은 적지 않는다', () {
      expect(left(60 * second - 1), '59.9');
      expect(left(30 * second + 49999), '30.0');
    });

    test('마지막 10초는 신호에 맞춰 센다', () {
      // 신호가 오픈보다 40ms 앞선 사람.
      const beat = -40000;
      expect(left(10 * second + 40000, beat: beat), '10');
      expect(left(9 * second + 40000, beat: beat), '9');
      expect(left(second + 40000, beat: beat), '1');
      expect(left(40001, beat: beat), '1');
      expect(left(40000, beat: beat), 'GO');
    });

    test('열린 뒤에는 지난 시간을 센다', () {
      expect(left(-2 * second), 'GO');
      expect(left(-3 * second), '+3.0');
      expect(left(-75 * second), '+1:15');
    });

    test('가까워질수록 커지기만 한다', () {
      var previous = 0.0;
      for (var n = 10; n >= 1; n--) {
        final text = countdownText(n * second, n * second, nowUs: 0);
        expect(text.text, '$n');
        expect(text.width, greaterThan(previous));
        previous = text.width;
      }
      expect(countdownText(0, 0, nowUs: 0).width, greaterThanOrEqualTo(previous));
    });
  });

  test('말로 적은 남은 시간', () {
    expect(spokenDuration(42 * second), '42초');
    expect(spokenDuration(18 * 60 * second), '18분');
    expect(spokenDuration(151 * 60 * second), '2시간 31분');
    expect(spokenDuration(25 * 3600 * second), '1일 1시간');
    expect(spokenDuration(80 * 3600 * second), '3일');
  });

  group('터치 시각', () {
    test('늦게 전달된 이벤트도 일어난 순간으로 읽는다', () {
      final clock = ManualClock(1000000);
      final events = EventClock(clock);
      // 엔진의 시계는 우리 시계보다 400ms 늦게 시작했습니다.
      Duration stamp(int us) => Duration(microseconds: us - 400000);

      // 전달이 1ms 걸린 이벤트가 하나라도 있으면 그 뒤로는 1ms 안에서 맞습니다.
      clock.us = 1001000;
      events.read(stamp(1000000));
      for (final (at, delay) in [
        (1100000, 9000),
        (1200000, 16000),
        (1300000, 3000),
      ]) {
        clock.us = at + delay;
        expect(events.read(stamp(at)), closeTo(at, 1000));
      }
    });

    test('기기가 잠들었다 깨면 새로 맞춘다', () {
      final clock = ManualClock(1000000);
      final events = EventClock(clock)
        ..read(const Duration(microseconds: 999000));
      // 엔진의 시계만 1분 동안 멈춰 있었습니다.
      clock.us = 63000000;
      expect(events.read(const Duration(microseconds: 2000000)), 63000000);
    });

    test('시각이 적혀 있지 않으면 지금으로 본다', () {
      final clock = ManualClock(777);
      expect(EventClock(clock).read(Duration.zero), 777);
    });
  });
}
