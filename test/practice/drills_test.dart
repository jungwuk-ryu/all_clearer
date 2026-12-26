import 'dart:math' as math;

import 'package:allclearer/app/data/settings.dart';
import 'package:allclearer/app/ui/practice/beat_drill.dart';
import 'package:allclearer/app/ui/practice/rehearsal_screen.dart';
import 'package:allclearer/app/ui/practice/seat_map.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_services.dart';

void main() {
  group('대기열 흉내', () {
    int rank(int delayUs, [int seed = 1]) =>
        QueueSimulation(delayUs: delayUs, random: math.Random(seed)).rank;

    test('늦을수록 뒤로 밀린다', () {
      var previous = 0;
      for (final ms in [0, 30, 100, 300, 1000, 3000]) {
        final now = rank(ms * 1000);
        expect(now, greaterThan(previous));
        previous = now;
      }
      expect(rank(0), 1);
      expect(rank(20000), lessThan(200), reason: '20ms면 맨 앞줄');
      expect(rank(1000000), greaterThan(10000), reason: '1초면 만 명 뒤');
    });

    test('기다리는 시간은 연습이 지루하지 않은 만큼만', () {
      for (final ms in [0, 500, 5000]) {
        final wait =
            QueueSimulation(delayUs: ms * 1000, random: math.Random(3)).waitUs;
        expect(wait, inInclusiveRange(900000, 7500000));
      }
    });

    test('천 단위 쉼표', () {
      expect(thousands(7), '7');
      expect(thousands(1234), '1,234');
      expect(thousands(1234567), '1,234,567');
    });
  });

  group('좌석 배치', () {
    test('통로에는 자리가 없고, 시간이 가면 줄기만 한다', () {
      for (var seed = 0; seed < 40; seed++) {
        final game = SeatGame(math.Random(seed));
        var previous = game.openCount(0);
        expect(previous, inInclusiveRange(15, 20));
        for (var seat = 0; seat < game.columns * game.rows; seat++) {
          if (game.isAisle(seat % game.columns)) {
            expect(game.wasOpen(seat), isFalse);
          }
        }
        for (var us = 0; us < 30000000; us += 500000) {
          final now = game.openCount(us);
          expect(now, lessThanOrEqualTo(previous));
          previous = now;
        }
      }
    });

    test('앞줄이 먼저 팔린다', () {
      var front = 0;
      var back = 0;
      for (var seed = 0; seed < 300; seed++) {
        final game = SeatGame(math.Random(seed));
        for (var seat = 0; seat < game.columns * game.rows; seat++) {
          if (!game.isOpen(seat, 2500000)) continue;
          final row = seat ~/ game.columns;
          if (row < 3) front++;
          if (row >= game.rows - 3) back++;
        }
      }
      expect(back, greaterThan(front * 1.3));
    });

    test('자리 번호는 통로를 건너뛰고 센다', () {
      final game = SeatGame(math.Random(1));
      expect(game.nameOf(0), '1열 1번');
      expect(game.nameOf(3), '1열 4번');
      expect(game.nameOf(5), '1열 5번');
      expect(game.nameOf(game.columns + 10), '2열 9번');
    });
  });

  testWidgets('손끝 맞추기는 누른 순간과 뗀 순간의 버릇을 따로 잰다', (tester) async {
    final world =
        await FakeWorld.create(settings: const Settings(onboarded: true));
    Future<void> run(int us) async {
      for (var left = us; left > 0; left -= 10000) {
        final d = Duration(microseconds: math.min(left, 10000));
        world.clock.advance(d);
        await tester.pump(d);
      }
    }

    final drill = BeatDrill(world.services, rounds: 3);
    await drill.start();
    expect(world.services.spotlight.has(drill), isTrue);
    expect(world.awake, isTrue);

    var pointer = 0;
    for (final (down, up) in [(-30000, 50000), (-20000, 60000), (10000, 90000)]) {
      await run(drill.beatLeftUs(world.clock.us) + down);
      final p = ++pointer;
      Duration stamp() => Duration(microseconds: world.clock.us);
      drill.pointerDown(PointerDownEvent(pointer: p, timeStamp: stamp()));
      await run(up - down);
      drill.pointerUp(PointerUpEvent(pointer: p, timeStamp: stamp()));
      await run(1000000);
    }
    expect([for (final t in drill.taps) (t.downUs, t.upUs)],
        [(-30000, 50000), (-20000, 60000), (10000, 90000)]);
    expect(drill.isRunning, isFalse);
    expect(world.services.spotlight.isBusy, isFalse);
    expect(world.sound.cues, isEmpty);
    expect(world.awake, isFalse);
    drill.dispose();
    await tester.pump(const Duration(seconds: 21));
  });

  testWidgets('박자에서 너무 먼 탭은 버린다', (tester) async {
    final world =
        await FakeWorld.create(settings: const Settings(onboarded: true));
    final drill = BeatDrill(world.services, rounds: 1);
    await drill.start();
    final early = world.clock.us;
    drill
      ..pointerDown(PointerDownEvent(
          pointer: 1, timeStamp: Duration(microseconds: early)))
      ..pointerUp(PointerUpEvent(
          pointer: 1, timeStamp: Duration(microseconds: early)));
    expect(drill.taps, isEmpty);
    drill.dispose();
    await tester.pump(const Duration(seconds: 21));
  });
}
