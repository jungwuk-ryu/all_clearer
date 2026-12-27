import 'package:allclearer/app/core/time/sync_types.dart';
import 'package:allclearer/app/core/time/time_source.dart';
import 'package:allclearer/app/core/timing/kst.dart';
import 'package:allclearer/app/core/timing/opening.dart';
import 'package:allclearer/app/data/settings.dart';
import 'package:allclearer/app/data/ticket.dart';
import 'package:allclearer/app/live/live_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_services.dart';
import '../support/samples.dart';

void main() {
  // 가짜 세상의 지금은 2027년 1월 5일 19시 42분입니다.
  final tonight = kst(2027, 1, 5, 20).epochUs;
  final nextWeek = kst(2027, 1, 12, 20).epochUs;
  const minute = 60000000;

  late WidgetTester tester;
  late FakeWorld world;
  final sessions = <LiveSession>[];

  /// 가짜 시계와 타이머를 함께 흘려보냅니다.
  Future<void> run(Duration duration) async {
    const step = Duration(milliseconds: 50);
    for (var left = duration; left > Duration.zero; left -= step) {
      world.clock.advance(step);
      await tester.pump(step);
    }
  }

  /// 신호까지 [leftUs]만큼 남을 때로 건너뜁니다.
  Future<void> jumpTo(LiveSession session, int leftUs) async {
    world.clock.us = session.beatAtUs - leftUs;
    await run(const Duration(milliseconds: 250));
  }

  LiveSession open(Ticket ticket, {bool embedded = false, bool save = true}) {
    if (save) world.store.saveTicket(ticket);
    final session = LiveSession(world.services, ticket, embedded: embedded);
    sessions.add(session);
    return session..start();
  }

  void test(String name, Future<void> Function() body,
          {Settings settings = const Settings(onboarded: true),
          bool online = true}) =>
      testWidgets(name, (t) async {
        tester = t;
        world = await FakeWorld.create(settings: settings, online: online);
        await body();
        for (final session in sessions) {
          session.dispose();
        }
        sessions.clear();
        // 소리 장치는 다 쓴 뒤 20초 있다가 닫힙니다.
        await tester.pump(const Duration(seconds: 21));
      });

  group('저절로 펼쳐진 칸', () {
    test('멀리 있는 오픈에는 요청을 보내지도, 화면을 켜 두지도 않는다', () async {
      open(concertTicket(nextWeek), embedded: true);
      await run(const Duration(seconds: 2));
      expect(world.backend.siteCalls, 0);
      expect(world.awake, isFalse);
    });

    test('사용자가 크게 열면 그때 맞추고 화면을 켜 둔다', () async {
      final session = open(concertTicket(nextWeek), embedded: true);
      await run(const Duration(seconds: 1));
      session.expanded = true;
      await run(const Duration(seconds: 1));
      expect(world.backend.siteCalls, 1);
      expect(world.awake, isTrue);
      expect(session.state.result, isNotNull);

      session.expanded = false;
      await run(const Duration(seconds: 1));
      expect(world.awake, isFalse);
    });

    test('매시 열리는 시계 때문에 화면을 밤새 켜 두지 않는다', () async {
      final session = open(
          concertTicket(tonight).copyWith(opening: RepeatOpening.onTheHour),
          embedded: true);
      await run(const Duration(seconds: 1));
      expect(world.awake, isFalse);
      session.expanded = true;
      expect(world.awake, isTrue);
    });

    test('오늘 열리는 티켓은 미리 맞춰 둔다', () async {
      open(concertTicket(tonight), embedded: true);
      await run(const Duration(seconds: 1));
      expect(world.backend.siteCalls, 1);
      expect(world.awake, isTrue);
    });
  });

  test('일부러 연 티켓은 며칠 뒤라도 바로 맞춘다', () async {
    final session = open(concertTicket(nextWeek));
    expect(session.state.borrowsStandard, isTrue);
    await run(const Duration(seconds: 1));
    expect(world.backend.siteCalls, 1);
    expect(session.state.borrowsStandard, isFalse);
  });

  test('장면은 남은 시간에 따라 바뀐다', () async {
    final session = open(concertTicket(tonight));
    await run(const Duration(seconds: 1));
    final seen = <LivePhase>[session.phase];
    session.addListener(() {
      if (seen.last != session.phase) seen.add(session.phase);
    });
    await jumpTo(session, minute + 400000);
    await run(const Duration(milliseconds: 500));
    await jumpTo(session, 12800000);
    await run(const Duration(milliseconds: 16500));
    expect(seen, [
      LivePhase.far,
      LivePhase.near,
      LivePhase.count,
      LivePhase.open,
      LivePhase.after,
    ]);
  });

  test('오픈 10분, 5분, 2분, 45초 전에 다시 맞춘다', () async {
    final session = open(concertTicket(tonight));
    await run(const Duration(seconds: 1));
    expect(world.backend.siteCalls, 1);
    var calls = 1;
    for (final seconds in [599, 299, 119]) {
      await jumpTo(session, seconds * 1000000);
      expect(world.backend.siteCalls, ++calls, reason: '$seconds초 전');
      await run(const Duration(seconds: 3));
      expect(world.backend.siteCalls, calls, reason: '한 번씩만');
    }
    // 45초 전은 방금 잰 지 74초가 지났을 때만 다시 잽니다.
    await jumpTo(session, 44000000);
    expect(world.backend.siteCalls, ++calls);
  });

  test('마지막 12초에는 새로 재지도, 시계를 바꾸지도 않는다', () async {
    final session = open(concertTicket(tonight));
    await run(const Duration(seconds: 1));
    await jumpTo(session, 11500000);
    final calls = world.backend.siteCalls;
    final beat = session.beatAtUs;

    world.backend.serverAheadUs = 400000;
    await session.resync();
    await session.state.sync(force: true);
    expect(world.backend.siteCalls, calls + 1, reason: '직접 부른 것만');
    await run(const Duration(seconds: 2));
    expect(session.beatAtUs, beat);
    expect(world.sound.cues, isNotEmpty);
  });

  test('신호는 화면이 말하는 순간과 같은 순간에 예약된다', () async {
    final session = open(concertTicket(tonight));
    await run(const Duration(seconds: 1));
    await jumpTo(session, 9000000);
    final last = world.sound.cues.last;
    expect(last.atUs, session.beatAtUs);
  });

  test('기기 시계로 세다가 그 시계가 고쳐지면 모두 함께 옮긴다', () async {
    final session = open(concertTicket(tonight));
    await run(const Duration(seconds: 1));
    expect(session.state.result!.verdict, ClockVerdict.deviceOnly);
    final before = session.beatAtUs;
    expect(world.pip.scene!.beatAtUs, before);

    // 3초 늦던 폰의 시계를 자동 시간 설정이 바로잡습니다.
    world.backend.deviceAheadUs += 3000000;
    await run(const Duration(milliseconds: 400));
    expect(session.beatAtUs, before - 3000000);
    expect(world.pip.scene!.beatAtUs, session.beatAtUs);
    await jumpTo(session, 11500000);
    final beat = session.beatAtUs;
    expect(world.sound.cues.last.atUs, beat);

    // 마지막 12초에는 이것도 그대로 둡니다.
    world.backend.deviceAheadUs += 1000000;
    await run(const Duration(seconds: 1));
    expect(session.beatAtUs, beat);
    expect(world.sound.cues.last.atUs, beat);
  }, online: false);

  test('되풀이되는 시계는 다음 차례로 넘어간다', () async {
    final session = open(const Ticket(
      id: 'clock',
      title: '',
      source: StandardSource(),
      opening: RepeatOpening.onTheHour,
    ), save: false);
    await run(const Duration(seconds: 1));
    final first = session.openUs;
    await jumpTo(session, 500000);
    await run(const Duration(seconds: 9));
    expect(session.openUs, first + 60 * minute);
    expect(session.phase, LivePhase.far);
  });

  test('티켓의 시각을 고치면 새 시각을 겨눈다', () async {
    final session = open(concertTicket(tonight));
    await run(const Duration(seconds: 1));
    world.store.saveTicket(
        session.ticket.copyWith(opening: OnceOpening(nextWeek)));
    expect(session.openUs, nextWeek);
  });

  test('다른 화면이 신호를 가져갔다가 돌려주면 이어서 울린다', () async {
    final below = open(concertTicket(tonight), embedded: true);
    await run(const Duration(seconds: 1));
    final above = LiveSession(world.services, concertTicket(nextWeek, id: 't9'));
    above.start();
    await run(const Duration(seconds: 1));
    expect(world.services.spotlight.has(above), isTrue);
    expect(world.pip.scene?.openAtUs, isNot(below.openAtUs));

    above.dispose();
    await run(const Duration(milliseconds: 300));
    expect(world.services.spotlight.has(below), isTrue);
    expect(world.pip.scene?.openAtUs, below.openAtUs);
    expect(world.awake, isTrue);
  });

  test('닫으면 신호와 작은 창과 화면 켜짐을 모두 놓는다', () async {
    final session = LiveSession(world.services, concertTicket(tonight));
    session.start();
    await run(const Duration(seconds: 1));
    await jumpTo(session, 30000000);
    await world.pip.enter(session.scene);
    session.dispose();
    await run(const Duration(milliseconds: 300));
    expect(world.sound.cues, isEmpty);
    expect(world.pip.active.value, isFalse);
    expect(world.pip.auto, isFalse);
    expect(world.awake, isFalse);
    expect(world.services.spotlight.isBusy, isFalse);
  });
}
