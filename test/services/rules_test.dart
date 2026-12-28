import 'package:allclearer/app/core/time/time_source.dart';
import 'package:allclearer/app/core/timing/kst.dart';
import 'package:allclearer/app/core/timing/opening.dart';
import 'package:allclearer/app/data/ticket.dart';
import 'package:allclearer/app/services/ad_service.dart';
import 'package:allclearer/app/services/reminders.dart';
import 'package:allclearer/app/services/spotlight.dart';
import 'package:allclearer/app/ui/home/home_view.dart';
import 'package:flutter_test/flutter_test.dart';

Ticket _ticket(String id, DateTime at, {Set<int> reminders = const {10}}) =>
    Ticket(
      id: id,
      title: '공연 $id',
      source: const StandardSource(),
      opening: OnceOpening.at(at),
      reminders: reminders,
    );

const _clock = Ticket(
  id: 'clock',
  title: '매시',
  source: StandardSource(),
  opening: RepeatOpening.onTheHour,
  reminders: {},
);

class _Performer implements Performer {
  int called = 0;

  @override
  void onSpotlight() => called++;
}

void main() {
  final now = kst(2027, 1, 5, 19, 42);

  group('오픈 알림', () {
    test('가까운 것부터 걸고, 지나간 알림은 걸지 않는다', () {
      final plans = planReminders([
        _ticket('b', kst(2027, 1, 6, 11), reminders: {1440, 60, 10}),
        _ticket('a', kst(2027, 1, 5, 20), reminders: {60, 10, 1}),
      ], nowUs: now.epochUs);
      expect([for (final p in plans) (p.ticketId, p.atUs)], [
        ('a', kst(2027, 1, 5, 19, 50).epochUs),
        ('a', kst(2027, 1, 5, 19, 59).epochUs),
        ('b', kst(2027, 1, 6, 10).epochUs),
        ('b', kst(2027, 1, 6, 10, 50).epochUs),
      ]);
      expect(plans.first.title, '10분 뒤에 열려요');
      expect(plans.first.body, '공연 a · 오후 8시');
      expect(plans.first.liveBody, '오후 8시에 열려요');
    });

    test('다음 알림이 오면 앞의 알림을 치우고, 마지막 것은 열린 뒤에 치운다', () {
      final plans = planReminders([
        _ticket('a', kst(2027, 1, 6, 20), reminders: {1440, 60, 10}),
      ], nowUs: kst(2027, 1, 5, 12).epochUs);
      expect([for (final p in plans) (p.minutes, p.untilUs, p.counts)], [
        (1440, kst(2027, 1, 6, 19).epochUs, false),
        (60, kst(2027, 1, 6, 19, 50).epochUs, true),
        (10, kst(2027, 1, 6, 20, 1).epochUs, true),
      ]);
    });

    test('이미 열린 티켓은 조용하다', () {
      expect(
          planReminders([_ticket('a', kst(2027, 1, 5, 19))],
              nowUs: now.epochUs),
          isEmpty);
    });

    test('매일 열리는 티켓은 날마다 되풀이하도록 한 번만 건다', () {
      final daily = Ticket(
        id: 'd',
        title: '매일 예약',
        source: const StandardSource(),
        opening: const RepeatOpening(RepeatUnit.day, 20 * 3600),
        reminders: const {1440, 60, 10},
      );
      // 19시 42분: 한 시간 전은 지났으니 내일부터, 10분 전은 오늘부터 울립니다.
      final plans = planReminders([daily], nowUs: now.epochUs);
      expect([for (final p in plans) (p.minutes, p.atUs, p.untilUs, p.daily)], [
        (
          10,
          kst(2027, 1, 5, 19, 50).epochUs,
          kst(2027, 1, 5, 20, 1).epochUs,
          true
        ),
        (
          60,
          kst(2027, 1, 6, 19).epochUs,
          kst(2027, 1, 6, 19, 50).epochUs,
          true
        ),
      ]);
      // 되풀이되는 알림은 처음 걸 때의 시각을 들고 다니므로 남은 시간을 세지 않습니다.
      expect(plans.any((p) => p.counts), isFalse);
    });

    test('매시나 매분 열리는 시계는 알리지 않는다', () {
      for (final unit in [RepeatUnit.hour, RepeatUnit.minute]) {
        final ticket = Ticket(
          id: unit.name,
          title: '',
          source: const StandardSource(),
          opening: RepeatOpening(unit),
        );
        expect(planReminders([ticket], nowUs: now.epochUs), isEmpty);
      }
    });

    test('떠 있던 알림은 티켓을 지우거나 시각을 고치면 치운다', () {
      final ticket = _ticket('a', kst(2027, 1, 5, 20), reminders: {60, 10});
      final shown = [
        for (final p in planReminders([ticket],
            nowUs: kst(2027, 1, 5, 12).epochUs))
          p.id,
      ];
      expect(shown.toSet(), hasLength(2));
      Set<int> fine(List<Ticket> tickets, [DateTime? at]) =>
          shownReminders(tickets, nowUs: (at ?? now).epochUs);
      expect(fine([ticket]), containsAll(shown));
      expect(fine([ticket], kst(2027, 1, 5, 20, 0, 30)), containsAll(shown),
          reason: '열린 뒤 1분까지는 그대로');
      expect(fine(const []), isEmpty, reason: '지운 티켓');
      final moved =
          ticket.copyWith(opening: OnceOpening.at(kst(2027, 1, 5, 21)));
      expect(fine([moved]).intersection(shown.toSet()), isEmpty);
      final fewer = ticket.copyWith(reminders: {10});
      expect(fine([fewer]).intersection(shown.toSet()), hasLength(1));
    });

    test('iOS가 받아 주는 64개를 넘지 않는다', () {
      final many = [
        for (var i = 0; i < 40; i++)
          _ticket('$i', kst(2027, 2, 1 + i % 28, 20),
              reminders: {1440, 60, 10}),
      ];
      expect(planReminders(many, nowUs: now.epochUs).length,
          lessThanOrEqualTo(64));
    });
  });

  group('광고', () {
    bool allowed(
      List<Ticket> tickets, {
      bool first = false,
      bool elsewhere = false,
      bool busy = false,
    }) =>
        AdService.canShow(
          tickets: tickets,
          nowUs: now.epochUs,
          firstLaunch: first,
          fromElsewhere: elsewhere,
          busy: busy,
        );

    test('오픈 30분 전부터 30분 뒤까지는 띄우지 않는다', () {
      expect(allowed([_ticket('a', kst(2027, 1, 5, 20))]), isFalse);
      expect(allowed([_ticket('a', kst(2027, 1, 5, 19, 20))]), isFalse);
      expect(allowed([_ticket('a', kst(2027, 1, 5, 20, 13))]), isTrue);
      expect(allowed([_ticket('a', kst(2027, 1, 5, 19, 10))]), isTrue);
    });

    test('첫 실행, 알림이나 공유로 들어왔을 때, 카운트다운 중에는 띄우지 않는다', () {
      expect(allowed(const []), isTrue);
      expect(allowed(const [], first: true), isFalse);
      expect(allowed(const [], elsewhere: true), isFalse);
      expect(allowed(const [], busy: true), isFalse);
    });

    test('매시 열리는 시계는 오픈으로 치지 않는다', () {
      expect(allowed(const [_clock]), isTrue);
    });

    test('매일 열리는 티켓도 앞뒤 30분은 조용하다', () {
      Ticket daily(int hour, int minute) => Ticket(
            id: 'd',
            title: '매일',
            source: const StandardSource(),
            opening:
                RepeatOpening(RepeatUnit.day, hour * 3600 + minute * 60),
          );
      expect(allowed([daily(20, 0)]), isFalse);
      expect(allowed([daily(19, 20)]), isFalse);
      expect(allowed([daily(20, 13)]), isTrue);
      expect(allowed([daily(19, 10)]), isTrue);
    });
  });

  group('홈의 순서', () {
    test('가까운 오픈이 맨 위, 되풀이되는 시계는 그 뒤', () {
      final groups = TicketGroups.of([
        _clock,
        _ticket('far', kst(2027, 1, 21, 8, 30)),
        _ticket('soon', kst(2027, 1, 5, 20)),
      ], nowUs: now.epochUs);
      expect([for (final t in groups.upcoming) t.id], ['soon', 'far', 'clock']);
      expect(groups.waiting, isEmpty);
    });

    test('열린 지 10분이 지나야 결과를 묻는다', () {
      final groups = TicketGroups.of([
        _ticket('fighting', kst(2027, 1, 5, 19, 35)),
        _ticket('done', kst(2027, 1, 5, 19, 30)),
      ], nowUs: now.epochUs);
      expect([for (final t in groups.upcoming) t.id], ['fighting']);
      expect([for (final t in groups.waiting) t.id], ['done']);
    });
  });

  test('신호는 맨 앞 화면이 쓰고, 닫히면 그 아래 화면이 이어받는다', () {
    final spotlight = Spotlight();
    final below = _Performer();
    final above = _Performer();
    spotlight
      ..take(below)
      ..take(above);
    expect(spotlight.has(above), isTrue);
    spotlight.leave(above);
    expect(spotlight.has(below), isTrue);
    expect(below.called, 1);

    // 뒤에 있던 화면이 먼저 닫혀도 앞 화면은 그대로입니다.
    spotlight
      ..take(above)
      ..leave(below);
    expect(spotlight.has(above), isTrue);
    expect(above.called, 0);
    spotlight.leave(above);
    expect(spotlight.isBusy, isFalse);
  });
}
