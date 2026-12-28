import 'package:allclearer/app/core/time/boundary_sampler.dart';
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
          bool online = true,
          bool naps = false}) =>
      testWidgets(name, (t) async {
        tester = t;
        world = await FakeWorld.create(
            settings: settings,
            online: online,
            clock: naps ? NappingClock(5000000000) : null);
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

  test('재지 못했으면 얼마 안 됐더라도 다음 때에 다시 잰다', () async {
    world.backend.failure = SyncFailure.timeout;
    final session = open(concertTicket(world.nowUs + 130 * 1000000));
    await run(const Duration(seconds: 1));
    expect(world.backend.siteCalls, 1);
    await jumpTo(session, 119000000);
    expect(world.backend.siteCalls, 2);
  });

  test('똑딱임이 드문드문해도 다시 맞추기를 건너뛰지 않는다', () async {
    final session = open(concertTicket(tonight));
    await run(const Duration(seconds: 1));
    // 뒤로 간 웹 페이지는 1분에 한 번만 깨어나기도 합니다.
    await jumpTo(session, 95000000);
    expect(world.backend.siteCalls, 2);
  });

  test('20초 전에 열어도 어긋난 서버의 시계로 센다', () async {
    world.backend
      ..serverAheadUs = 2310000
      ..takes = const Duration(seconds: 40)
      ..usableAfter = const Duration(seconds: 11);
    final session = open(concertTicket(world.nowUs + 22 * 1000000));
    await run(const Duration(milliseconds: 10400));
    expect(session.phase, LivePhase.count, reason: '표준시로 세는 중');
    expect(session.clock.offsetUs, world.backend.offsetUs);
    // 다 재지 않았어도 쓸 만한 것이 나오면 그것으로 셉니다.
    await run(const Duration(milliseconds: 1500));
    expect(session.clock.offsetUs,
        closeTo(world.backend.offsetUs + 2310000, 1000));
    expect(session.state.isMeasuring, isTrue);
    expect(world.sound.cues.last.atUs, session.beatAtUs);
    await run(const Duration(seconds: 5));
    expect(session.state.isMeasuring, isFalse);
  });

  test('덜 읽은 시계로 세기 시작했으면 6초 전까지 마저 재서 한 번만 바로잡는다', () async {
    world.backend
      ..serverAheadUs = 140000
      ..takes = const Duration(seconds: 40)
      ..usableAfter = const Duration(seconds: 3);
    final session = open(concertTicket(world.nowUs + 16 * 1000000));
    final beats = <int>{session.beatAtUs};
    session.addListener(() => beats.add(session.beatAtUs));
    await run(const Duration(seconds: 5));
    expect(session.state.isDraft, isTrue);
    final rough = session.beatAtUs;
    // 마저 재 보니 60ms 더 앞서 있었습니다.
    world.backend.serverAheadUs = 200000;
    await run(const Duration(seconds: 4));
    expect(session.beatAtUs, rough, reason: '세는 동안에는 흔들지 않는다');
    await run(const Duration(milliseconds: 1500));
    expect(session.state.isMeasuring, isFalse);
    expect(session.beatAtUs, rough - 60000);
    expect(world.sound.cues.last.atUs, session.beatAtUs);
    await run(const Duration(seconds: 5));
    expect(beats, hasLength(3), reason: '표준시, 덜 읽은 것, 다 읽은 것');
  });

  test('오픈이 코앞인데 재지 못했으면 될 때까지 몇 초마다 다시 물어본다', () async {
    world.backend.failure = SyncFailure.offline;
    final session = open(concertTicket(world.nowUs + 40 * 1000000));
    await run(const Duration(milliseconds: 4500));
    expect(world.backend.siteCalls, 1, reason: '방금 실패한 것을 바로 또 부르지 않는다');
    await run(const Duration(seconds: 11));
    expect(world.backend.siteCalls, 4);
    world.backend
      ..failure = null
      ..serverAheadUs = 2310000;
    await run(const Duration(seconds: 6));
    expect(world.backend.siteCalls, 5);
    expect(session.clock.offsetUs,
        closeTo(world.backend.offsetUs + 2310000, 1000));
    // 한 번 쟀으면 그만입니다.
    await run(const Duration(seconds: 12));
    expect(world.backend.siteCalls, 5);
  });

  test('시각을 알려 주지 않는 서버에는 자꾸 묻지 않는다', () async {
    world.backend.failure = SyncFailure.noDate;
    open(concertTicket(world.nowUs + 40 * 1000000));
    await run(const Duration(seconds: 30));
    expect(world.backend.siteCalls, lessThanOrEqualTo(2));
  });

  group('첫 화면이 먼저 재기 시작한 것도', () {
    /// 오픈 [seconds]초 전에, 이미 재고 있는 티켓을 엽니다.
    LiveSession late(int seconds) {
      final ticket = concertTicket(world.nowUs + seconds * 1000000);
      // 첫 화면은 마감을 모른 채 미리 맞춥니다.
      world.services.clocks.sync(ticket.source).ignore();
      return open(ticket);
    }

    test('박자가 시작되기 전에 지금까지 읽은 것으로 센다', () async {
      world.backend
        ..serverAheadUs = 2310000
        ..takes = const Duration(seconds: 109)
        ..usableAfter = const Duration(seconds: 8);
      final session = late(100);
      await run(const Duration(seconds: 85));
      expect(session.clock.offsetUs, world.backend.offsetUs);
      await run(const Duration(milliseconds: 1500));
      expect(session.clock.offsetUs,
          closeTo(world.backend.offsetUs + 2310000, 1000));
      final beat = session.beatAtUs;
      await run(const Duration(seconds: 9));
      expect(session.state.isMeasuring, isFalse);
      expect(session.beatAtUs, beat);
      expect(world.sound.cues.last.atUs, beat);
      expect(world.backend.siteCalls, 1);
    });

    test('아무것도 듣지 못했으면 6초 전에 그만둔다', () async {
      world.backend
        ..serverAheadUs = 2310000
        ..takes = const Duration(seconds: 37);
      final session = late(40);
      await run(const Duration(seconds: 33));
      expect(session.state.isMeasuring, isTrue);
      final beat = session.beatAtUs;
      await run(const Duration(milliseconds: 1300));
      expect(session.state.isMeasuring, isFalse);
      expect(session.state.result!.failure, SyncFailure.timeout);
      // 3초를 남기고 도착한 결과로 박자를 흔들지 않습니다.
      await run(const Duration(seconds: 5));
      expect(session.beatAtUs, beat);
      expect(world.sound.cues.last.atUs, beat);
    });

    test('들어온 지 몇 초 만에 열려도', () async {
      world.backend
        ..takes = const Duration(seconds: 9)
        ..serverAheadUs = 2310000;
      final session = late(8);
      final beat = session.beatAtUs;
      await run(const Duration(milliseconds: 7800));
      expect(session.beatAtUs, beat);
      expect(world.backend.siteCalls, 1);
    });
  });

  test('틀린 폰의 시계로 마지막 12초에 들어섰어도 표준시를 얻으면 고친다', () async {
    world.backend.deviceAheadUs = -3000000;
    final session = open(concertTicket(world.nowUs + 9 * 1000000));
    await run(const Duration(seconds: 1));
    final wrong = session.beatAtUs;
    expect(world.sound.cues.last.atUs, wrong);

    world.backend.online = true;
    await world.services.clocks.standard();
    await run(const Duration(milliseconds: 400));
    expect(session.beatAtUs, wrong - 3000000);
    expect(world.sound.cues.last.atUs, session.beatAtUs);
    expect(world.pip.scene!.beatAtUs, session.beatAtUs);
  }, online: false);

  test('빠른 폰의 시계로는 다 온 줄 알았던 오픈도 다시 센다', () async {
    world.backend.deviceAheadUs = 100 * 1000000;
    final session = open(concertTicket(world.nowUs + 105 * 1000000));
    await run(const Duration(seconds: 7));
    expect(session.phase, LivePhase.open);

    world.backend
      ..online = true
      ..serverAheadUs = 2310000;
    await world.services.clocks.standard();
    await run(const Duration(milliseconds: 400));
    expect(session.phase, LivePhase.far);
    // 얼려 둔 시계가 풀렸으므로 서버도 바로 재고, 그것을 받아들입니다.
    expect(session.clock.offsetUs,
        closeTo(world.backend.offsetUs + 2310000, 1000));
    final calls = world.backend.siteCalls;
    await jumpTo(session, 24000000);
    expect(world.backend.siteCalls, calls + 1);
  }, online: false);

  test('빠른 폰의 시계로 예약한 박자는 표준시를 얻는 순간 거둔다', () async {
    world.backend.deviceAheadUs = 100 * 1000000;
    final session = open(concertTicket(world.nowUs + 110 * 1000000));
    await run(const Duration(seconds: 1));
    expect(world.sound.cues, isNotEmpty);

    world.backend.online = true;
    await world.services.clocks.standard();
    await run(const Duration(milliseconds: 400));
    expect(session.phase, LivePhase.far);
    expect(world.sound.cues, isEmpty);
    expect(world.haptics.cues, isEmpty);
  }, online: false);

  test('느린 폰이 뒤늦게 알아챈 지난 오픈은 울리지 않는다', () async {
    world.backend.deviceAheadUs = -minute;
    final session = open(concertTicket(world.nowUs + 10 * 1000000));
    await run(const Duration(seconds: 15));
    expect(session.phase, LivePhase.near);
    // 그때까지는 폰의 시계밖에 몰랐습니다.
    expect(world.voice.spoken, ['1분 남았어요']);
    world.backend.online = true;
    await world.services.clocks.standard();
    await run(const Duration(milliseconds: 400));
    expect(session.phase, LivePhase.after);
    expect(world.services.cues.isArmed, isFalse);
    await run(const Duration(seconds: 70));
    expect(world.sound.cues, isEmpty);
    expect(world.voice.spoken, hasLength(1));
  }, online: false);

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

  test('시계가 바로잡히면 되풀이되는 차례도 다시 고른다', () async {
    world.backend.deviceAheadUs = 150 * 1000000;
    final session = open(const Ticket(
      id: 'clock',
      title: '',
      source: SiteSource('ticket.melon.com'),
      opening: RepeatOpening(RepeatUnit.minute),
    ), save: false);
    await run(const Duration(seconds: 1));
    final wrong = session.openUs;
    world.backend.online = true;
    await world.services.clocks.standard();
    await run(const Duration(milliseconds: 400));
    expect(session.openUs, lessThan(wrong));
    expect(session.openUs, session.ticket.opening.nextUs(world.nowUs));
  }, online: false);

  test('같은 예매처라도 티켓마다 고정한 시계로 센다', () async {
    world.backend.serverAheadUs = 2310000;
    final pinned =
        concertTicket(tonight).copyWith(basis: ClockBasis.standard);
    final below = open(pinned, embedded: true);
    await run(const Duration(seconds: 1));
    final above = open(concertTicket(tonight, id: 't9'));
    await run(const Duration(seconds: 1));
    final standard = world.backend.offsetUs;
    expect(below.clock.offsetUs, standard);
    expect(above.clock.offsetUs, closeTo(standard + 2310000, 1000));
    expect(above.owner, ClockOwner.server);

    above.edit(above.ticket.copyWith(basis: ClockBasis.standard));
    expect(above.clock.offsetUs, standard);
    above.edit(above.ticket.copyWith(basis: ClockBasis.auto));
    below.edit(below.ticket.copyWith(title: '새 이름'));
    expect(above.clock.offsetUs, closeTo(standard + 2310000, 1000));
    expect(below.clock.offsetUs, standard);
  });

  test('웹에서 기기가 잠들었다 깨어나면 바로 다시 맞춘다', () async {
    final session = open(concertTicket(tonight));
    await run(const Duration(seconds: 1));
    final before = session.beatAtUs;
    expect(world.backend.siteCalls, 1);

    // 단조 시계는 잠든 5분을 모릅니다.
    world.backend.extraUs += 5 * minute;
    await run(const Duration(milliseconds: 400));
    expect(world.backend.siteCalls, 2);
    expect(session.beatAtUs, before - 5 * minute);
  }, naps: true);

  test('깨어나 보니 이미 지난 오픈이면 뒤늦게 울리지 않는다', () async {
    final session = open(concertTicket(world.nowUs + 3 * minute));
    await run(const Duration(seconds: 1));
    expect(world.services.cues.isArmed, isTrue);
    world.backend.extraUs += 10 * minute;
    await run(const Duration(milliseconds: 600));
    expect(session.phase, LivePhase.after);
    expect(world.services.cues.isArmed, isFalse);
    await run(const Duration(minutes: 3));
    expect(world.sound.cues, isEmpty);
    expect(world.voice.spoken, isEmpty);
  }, naps: true);

  group('연습하는 사이에', () {
    LiveSession rehearse(Ticket ticket) {
      final session = LiveSession(world.services, ticket, rehearsal: true);
      sessions.add(session);
      return session..start();
    }

    for (final takes in const [
      Duration(milliseconds: 200),
      Duration(seconds: 7),
    ]) {
      test('서버를 다 재어도 박자는 흔들리지 않는다 (${takes.inMilliseconds}ms)', () async {
        world.backend
          ..serverAheadUs = 2310000
          ..takes = takes;
        final ticket = concertTicket(nextWeek);
        final session = rehearse(ticket);
        world.services.clocks.sync(ticket.source).ignore();
        final beat = session.beatAtUs;
        await run(const Duration(seconds: 9));
        expect(session.state.result!.verdict, ClockVerdict.skewed);
        expect(session.beatAtUs, beat);
        expect(world.sound.cues.last.atUs, beat);
        expect(world.backend.siteCalls, 1);
      });
    }

    test('빠른 폰이 표준시를 얻어도 흔들리지 않는다', () async {
      world.backend.deviceAheadUs = 100 * 1000000;
      final session = rehearse(concertTicket(nextWeek));
      await run(const Duration(seconds: 6));
      final beat = session.beatAtUs;
      world.backend.online = true;
      await world.services.clocks.standard();
      await run(const Duration(seconds: 1));
      expect(session.beatAtUs, beat);
      expect(session.phase, LivePhase.count);
    }, online: false);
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
