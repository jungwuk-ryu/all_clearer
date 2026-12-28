import 'package:allclearer/app/core/time/time_source.dart';
import 'package:allclearer/app/core/timing/kst.dart';
import 'package:allclearer/app/core/timing/opening.dart';
import 'package:allclearer/app/data/ticket.dart';
import 'package:allclearer/app/services/reminders.dart';
import 'package:allclearer/app/ui/editor/ticket_editor.dart';
import 'package:allclearer/app/ui/live/live_screen.dart';
import 'package:allclearer/app/ui/settings/settings_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_services.dart';
import '../support/samples.dart';
import '../support/stage.dart';

/// 첫 화면과 티켓을 만들고 고치는 길.
void main() {
  // 가짜 세상의 지금은 2027년 1월 5일 19시 42분입니다.
  final tomorrow = kst(2027, 1, 6, 20).epochUs;
  const name = '별빛밴드 겨울 콘서트';

  /// 숫자는 그림이라 찾지 못합니다. 목록의 작은 티켓에 적힌 글을 봅니다.
  void two(FakeWorld w) => w.store
    ..saveTicket(concertTicket(w.nowUs + 3600000000, id: 'soon', title: '리허설'))
    ..saveTicket(concertTicket(tomorrow));

  group('켜 둔 채로 시간이 지나면', () {
    testWidgets('자정에 내일이 오늘로 바뀐다', (tester) async {
      final stage = await Stage.open(tester, Device.phone, setUp: two);
      expect(findWords('내일'), findsOneWidget);
      await stage.wait(const Duration(hours: 4, minutes: 17));
      expect(findWords('내일'), findsOneWidget, reason: '23시 59분');
      await stage.wait(const Duration(minutes: 2));
      expect(findWords('내일'), findsNothing);
      await stage.close();
    });

    testWidgets('열린 지 10분이 지나면 결과를 묻는다', (tester) async {
      final stage = await Stage.open(tester, Device.phone,
          setUp: (w) => w.store.saveTicket(concertTicket(w.nowUs + 60000000)));
      await stage.wait(const Duration(minutes: 10, seconds: 30));
      expect(find.text('어떻게 됐어요?'), findsNothing);
      await stage.wait(const Duration(minutes: 1));
      expect(find.text('어떻게 됐어요?'), findsOneWidget);
      await stage.close();
    });

    testWidgets('잠들었다 깨어나도 바로 맞춘다', (tester) async {
      final stage = await Stage.open(tester, Device.phone, setUp: two);
      // 앱이 멈춘 동안에는 타이머도 울리지 않습니다.
      stage.world.clock.advance(const Duration(hours: 10));
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await stage.run(const Duration(milliseconds: 100));
      expect(findWords('내일'), findsNothing);
      await stage.close();
    });
  });

  testWidgets('메뉴에서 고치는 동안 알림을 눌러도 카운트다운이 닫히지 않는다', (tester) async {
    final stage = await Stage.open(tester, Device.phone,
        setUp: (w) => w.store.saveTicket(concertTicket(tomorrow)));
    await tester.longPress(findWords(name));
    await stage.run(const Duration(milliseconds: 600));
    await stage.tapText('고치기');
    await stage.run(const Duration(milliseconds: 600));
    expect(find.byType(TicketEditor), findsOneWidget);
    stage.world.reminders.opened.value = 't1';
    await stage.run(const Duration(seconds: 2));
    expect(find.byType(TicketEditor), findsNothing);
    expect(find.byType(LiveScreen), findsOneWidget);
    await stage.close();
  });

  group('붙여넣기', () {
    Future<Stage> paste(WidgetTester tester, String text) async {
      final stage = await Stage.open(tester, Device.phone);
      stage.copy(text);
      await stage.tapText('공지 붙여넣기');
      await stage.run(const Duration(milliseconds: 600));
      return stage;
    }

    Future<Ticket> save(Stage stage) async {
      await stage.tapText('티켓 만들기');
      await stage.run(const Duration(milliseconds: 600));
      return stage.world.store.tickets.single;
    }

    testWidgets('시각이 없으면 직접 고르라고 한다', (tester) async {
      final stage = await paste(tester, '별빛밴드 겨울 콘서트\n예매처: 멜론티켓');
      expect(findWords('오픈 시각은 글에 없어요'), findsOneWidget);
      expect(findWords('공지에서 찾은 내용으로 채웠어요'), findsNothing);
      expect(find.text('티켓 만들기'), findsOneWidget, reason: '예매처는 골라 둔다');
      await stage.close();
    });

    testWidgets('공지가 아닌 글로 칸을 채우지 않는다', (tester) async {
      final stage = await paste(tester, '이따 저녁에 뭐 먹을래?');
      expect(findWords('글에서 오픈 시각을 찾지 못했어요'), findsOneWidget);
      expect(findWords('이따 저녁에'), findsNothing);
      expect(find.text('이 글로 채우기'), findsOneWidget);
      await stage.close();
    });

    testWidgets('매일 열리는 티켓도 그대로 옮긴다', (tester) async {
      final stage = await paste(
          tester, '캠핑장 예약\n예매처: 숲나들e\n티켓 오픈: 매일 10:00');
      expect(findWords('공지에서 찾은 내용으로 채웠어요'), findsOneWidget);
      final ticket = await save(stage);
      expect(ticket.opening, const RepeatOpening(RepeatUnit.day, 36000));
      expect(ticket.displayTitle, '캠핑장 예약');
      await stage.close();
    });

    const twoShops = '$name\n선예매 1월 6일(수) 20:00 멜론티켓\n'
        '일반예매 1월 8일(금) 20:00 YES24';

    testWidgets('고른 오픈을 파는 곳으로 예매처도 바뀐다', (tester) async {
      final stage = await paste(tester, twoShops);
      await stage.tap(findWords('일반예매 · YES24 티켓'));
      final ticket = await save(stage);
      expect(ticket.source, SiteSource('ticket.yes24.com'));
      expect(ticket.opening, OnceOpening.at(kst(2027, 1, 8, 20)));
      await stage.close();
    });

    testWidgets('손으로 고른 예매처는 바꾸지 않는다', (tester) async {
      final stage = await paste(tester, twoShops);
      await stage.tapText('티켓링크');
      await stage.tap(findWords('일반예매 · YES24 티켓'));
      final ticket = await save(stage);
      expect(ticket.source, SiteSource('www.ticketlink.co.kr'));
      expect(ticket.opening, OnceOpening.at(kst(2027, 1, 8, 20)));
      await stage.close();
    });

    testWidgets('공연 날짜뿐이면 맞는지 물어본다', (tester) async {
      final stage = await paste(
          tester, '$name\n공연일시: 2027년 2월 20일(토) 오후 6시\n멜론티켓');
      expect(findWords('공연이나 마감 시각 같아요'), findsOneWidget);
      await stage.close();
    });
  });

  group('알림 허락', () {
    Future<Stage> edited(WidgetTester tester, ReminderAccess access) async {
      final stage = await Stage.open(tester, Device.phone,
          setUp: (w) => w.store.saveTicket(concertTicket(tomorrow)));
      stage.world.reminders.access = access;
      await tester.longPress(findWords(name));
      await stage.run(const Duration(milliseconds: 600));
      await stage.tapText('고치기');
      await stage.run(const Duration(milliseconds: 600));
      await stage.tapText('고친 내용 저장');
      await stage.run(const Duration(milliseconds: 600));
      return stage;
    }

    testWidgets('고친 티켓에도 구하고, 꺼져 있으면 말해 준다', (tester) async {
      final stage = await edited(tester, ReminderAccess.off);
      expect(stage.world.reminders.asked, 1);
      expect(findWords('기기에서 알림이 꺼져 있어요'), findsOneWidget);
      await stage.close();
    });

    testWidgets('늦을 수 있으면 까닭을 말하고 한 번만 부탁한다', (tester) async {
      final stage = await edited(tester, ReminderAccess.delayed);
      expect(findWords('제시간에 알려드릴까요?'), findsOneWidget);
      await stage.tapText('괜찮아요');
      await stage.run(const Duration(milliseconds: 600));
      expect(stage.world.reminders.askedExact, 0);

      await tester.longPress(findWords(name));
      await stage.run(const Duration(milliseconds: 600));
      await stage.tapText('고치기');
      await stage.run(const Duration(milliseconds: 600));
      await stage.tapText('고친 내용 저장');
      await stage.run(const Duration(milliseconds: 600));
      expect(findWords('제시간에 알려드릴까요?'), findsNothing);
      await stage.close();
    });

    testWidgets('설정 화면에서 켤 수 있다', (tester) async {
      final stage = await Stage.open(tester, Device.phone);
      stage.world.reminders.access = ReminderAccess.off;
      await stage.tapLabel('설정');
      await stage.run(const Duration(milliseconds: 600));
      expect(find.byType(SettingsScreen), findsOneWidget);
      await stage.tapText('알림 켜기');
      expect(stage.world.reminders.openedSettings, 1);
      stage.world.reminders.access = ReminderAccess.ready;
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await stage.run(const Duration(milliseconds: 200));
      expect(find.text('알림 켜기'), findsNothing);
      await stage.close();
    });
  });
}
